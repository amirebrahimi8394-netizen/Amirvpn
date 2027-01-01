package dnstt

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/tls"
	"encoding/base32"
	"encoding/binary"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"

	"golang.org/x/net/dns/dnsmessage"

	"github.com/amirvpn/amirvpn/core/internal/egress"
)

var dnsBase32 = base32.StdEncoding.WithPadding(base32.NoPadding)

const (
	maxDNSLabelLen = 63
	maxDNSNameLen  = 253
)

// EncodeQueryName encodes payload into lowercase base32 DNS labels prepended to
// domain (compatible with DNSTT TXT tunnel framing).
func EncodeQueryName(domain string, payload []byte) (string, error) {
	domain = strings.TrimSuffix(strings.ToLower(strings.TrimSpace(domain)), ".")
	if domain == "" {
		return "", fmt.Errorf("empty tunnel domain")
	}
	encoded := strings.ToLower(dnsBase32.EncodeToString(payload))
	if encoded == "" {
		return "", fmt.Errorf("empty tunnel payload")
	}
	var b strings.Builder
	for len(encoded) > 0 {
		n := maxDNSLabelLen
		if len(encoded) < n {
			n = len(encoded)
		}
		b.WriteString(encoded[:n])
		b.WriteByte('.')
		encoded = encoded[n:]
	}
	b.WriteString(domain)
	name := b.String()
	if len(name) > maxDNSNameLen {
		return "", fmt.Errorf("encoded DNS query name too long (%d > %d)", len(name), maxDNSNameLen)
	}
	return name, nil
}

// DecodeQueryName reverses EncodeQueryName for testing and diagnostics.
func DecodeQueryName(qname, domain string) ([]byte, error) {
	qname = strings.TrimSuffix(strings.ToLower(strings.TrimSpace(qname)), ".")
	domain = strings.TrimSuffix(strings.ToLower(strings.TrimSpace(domain)), ".")
	suffix := "." + domain
	if !strings.HasSuffix(qname, suffix) {
		return nil, fmt.Errorf("query name %q does not match domain %q", qname, domain)
	}
	prefix := strings.TrimSuffix(qname, suffix)
	raw := strings.ToUpper(strings.ReplaceAll(prefix, ".", ""))
	return dnsBase32.DecodeString(raw)
}

// BuildTXTQuery builds a DNS wire query for qname with TypeTXT and EDNS0 OPT.
func BuildTXTQuery(id uint16, qname string, udpSize uint16) ([]byte, error) {
	if !strings.HasSuffix(qname, ".") {
		qname += "."
	}
	name, err := dnsmessage.NewName(qname)
	if err != nil {
		return nil, fmt.Errorf("invalid DNS name %q: %w", qname, err)
	}
	if udpSize < 512 {
		udpSize = DefaultMTU
	}
	msg := dnsmessage.Message{
		Header: dnsmessage.Header{
			ID:               id,
			RecursionDesired: true,
		},
		Questions: []dnsmessage.Question{
			{
				Name:  name,
				Type:  dnsmessage.TypeTXT,
				Class: dnsmessage.ClassINET,
			},
		},
		Additionals: []dnsmessage.Resource{
			{
				Header: dnsmessage.ResourceHeader{
					Name:  dnsmessage.MustNewName("."),
					Type:  dnsmessage.TypeOPT,
					Class: dnsmessage.Class(udpSize),
				},
				Body: &dnsmessage.OPTResource{},
			},
		},
	}
	return msg.Pack()
}

// BuildAQuery builds a simple TypeA DNS wire query used by the resolver scanner.
func BuildAQuery(id uint16, qname string) ([]byte, error) {
	if !strings.HasSuffix(qname, ".") {
		qname += "."
	}
	name, err := dnsmessage.NewName(qname)
	if err != nil {
		return nil, fmt.Errorf("invalid DNS name %q: %w", qname, err)
	}
	msg := dnsmessage.Message{
		Header: dnsmessage.Header{
			ID:               id,
			RecursionDesired: true,
		},
		Questions: []dnsmessage.Question{
			{
				Name:  name,
				Type:  dnsmessage.TypeA,
				Class: dnsmessage.ClassINET,
			},
		},
	}
	return msg.Pack()
}

// ParseTXTResponse parses a DNS wire response and returns the concatenated TXT
// payload bytes.
func ParseTXTResponse(wire []byte) ([]byte, error) {
	var p dnsmessage.Parser
	hdr, err := p.Start(wire)
	if err != nil {
		return nil, fmt.Errorf("parse DNS header: %w", err)
	}
	if !hdr.Response {
		return nil, fmt.Errorf("DNS packet is not a response")
	}
	if hdr.RCode != dnsmessage.RCodeSuccess {
		return nil, fmt.Errorf("DNS response RCode=%s", hdr.RCode.String())
	}
	if err := p.SkipAllQuestions(); err != nil {
		return nil, fmt.Errorf("skip DNS questions: %w", err)
	}
	var out bytes.Buffer
	for {
		rh, err := p.AnswerHeader()
		if err == dnsmessage.ErrSectionDone {
			break
		}
		if err != nil {
			return nil, fmt.Errorf("read DNS answer header: %w", err)
		}
		if rh.Type != dnsmessage.TypeTXT {
			if err := p.SkipAnswer(); err != nil {
				return nil, err
			}
			continue
		}
		txt, err := p.TXTResource()
		if err != nil {
			return nil, fmt.Errorf("read TXT resource: %w", err)
		}
		for _, part := range txt.TXT {
			out.WriteString(part)
		}
	}
	return out.Bytes(), nil
}

// randomQueryID returns a cryptographically random 16-bit DNS transaction ID.
func randomQueryID() uint16 {
	var b [2]byte
	_, _ = rand.Read(b[:])
	return binary.BigEndian.Uint16(b[:])
}

// Exchange sends a raw DNS wire query over UDP, DoH, or DoT using egress so
// packets bypass the TUN adapter and never loop.
func Exchange(ctx context.Context, transport, resolverAddr string, query []byte, timeout time.Duration) ([]byte, error) {
	if timeout <= 0 {
		timeout = DefaultTimeout
	}
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	switch transport {
	case TransportDoH:
		return exchangeDoH(ctx, resolverAddr, query)
	case TransportDoT:
		return exchangeDoT(ctx, resolverAddr, query, timeout)
	default:
		return exchangeUDP(ctx, resolverAddr, query, timeout)
	}
}

func exchangeUDP(ctx context.Context, addr string, query []byte, timeout time.Duration) ([]byte, error) {
	conn, err := egress.DialContext(ctx, "udp", addr)
	if err != nil {
		return nil, fmt.Errorf("dial UDP resolver %s: %w", addr, err)
	}
	defer conn.Close()

	deadline := time.Now().Add(timeout)
	if d, ok := ctx.Deadline(); ok && d.Before(deadline) {
		deadline = d
	}
	_ = conn.SetDeadline(deadline)

	if _, err := conn.Write(query); err != nil {
		return nil, fmt.Errorf("write UDP DNS query: %w", err)
	}
	buf := make([]byte, 4096)
	n, err := conn.Read(buf)
	if err != nil {
		return nil, fmt.Errorf("read UDP DNS response: %w", err)
	}
	return buf[:n], nil
}

func exchangeDoT(ctx context.Context, addr string, query []byte, timeout time.Duration) ([]byte, error) {
	raw, err := egress.DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, fmt.Errorf("dial DoT resolver %s: %w", addr, err)
	}
	defer raw.Close()

	deadline := time.Now().Add(timeout)
	if d, ok := ctx.Deadline(); ok && d.Before(deadline) {
		deadline = d
	}
	_ = raw.SetDeadline(deadline)

	tlsConn := tls.Client(raw, &tls.Config{
		MinVersion:         tls.VersionTLS12,
		InsecureSkipVerify: false,
		ServerName:         hostWithoutPort(addr),
	})
	if err := tlsConn.HandshakeContext(ctx); err != nil {
		return nil, fmt.Errorf("DoT TLS handshake %s: %w", addr, err)
	}
	frame := make([]byte, 2+len(query))
	binary.BigEndian.PutUint16(frame[:2], uint16(len(query)))
	copy(frame[2:], query)
	if _, err := tlsConn.Write(frame); err != nil {
		return nil, fmt.Errorf("write DoT query: %w", err)
	}
	var lenBuf [2]byte
	if _, err := io.ReadFull(tlsConn, lenBuf[:]); err != nil {
		return nil, fmt.Errorf("read DoT response length: %w", err)
	}
	respLen := int(binary.BigEndian.Uint16(lenBuf[:]))
	if respLen == 0 || respLen > 65535 {
		return nil, fmt.Errorf("invalid DoT response length %d", respLen)
	}
	resp := make([]byte, respLen)
	if _, err := io.ReadFull(tlsConn, resp); err != nil {
		return nil, fmt.Errorf("read DoT response body: %w", err)
	}
	return resp, nil
}

func exchangeDoH(ctx context.Context, endpoint string, query []byte) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(query))
	if err != nil {
		return nil, fmt.Errorf("build DoH request: %w", err)
	}
	req.Header.Set("Content-Type", "application/dns-message")
	req.Header.Set("Accept", "application/dns-message")

	client := &http.Client{
		Transport: &http.Transport{
			DialContext:       egress.DialContext,
			ForceAttemptHTTP2: true,
		},
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("DoH POST %s: %w", endpoint, err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("DoH HTTP %d from %s", resp.StatusCode, endpoint)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 65536))
	if err != nil {
		return nil, fmt.Errorf("read DoH response: %w", err)
	}
	return body, nil
}

func hostWithoutPort(addr string) string {
	if i := strings.LastIndex(addr, ":"); i > 0 {
		return strings.Trim(addr[:i], "[]")
	}
	return addr
}

package egress

import (
	"bufio"
	"context"
	"crypto/rand"
	"crypto/sha1"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"

	utls "github.com/refraction-networking/utls"

	"github.com/amirvpn/amirvpn/core/internal/firefoxtls"
	"github.com/amirvpn/amirvpn/core/internal/hellosplit"
)

const wsGUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

// VLESSWSConfig holds connection settings for a VLESS-over-WebSocket
// tunnel endpoint (such as Cloudflare Workers or Pages).
type VLESSWSConfig struct {
	// Address is the TCP host or IP to dial (e.g. a Cloudflare edge IP).
	// When empty, Host is dialed directly.
	Address string
	// Port is the remote TCP port (defaults to 443).
	Port int
	// Host is the HTTP Host header and TLS SNI server name.
	Host string
	// UUID is the 16-byte VLESS user identifier in standard UUID form.
	UUID string
	// Path is the WebSocket request path (defaults to "/").
	Path string
	// Fragment selects the hellosplit ClientHello mode ("sni", "record",
	// "first-byte", "off", or ""/"auto" which defaults to "sni").
	Fragment string
	// Fingerprint selects the uTLS browser preset ("chrome", "firefox",
	// "random", or "go"). Defaults to "chrome".
	Fingerprint string
	// RootCAs overrides the TLS root certificate pool (used in tests).
	RootCAs *x509.CertPool
	// InsecureSkipVerify skips TLS verification (intended for unit tests only).
	InsecureSkipVerify bool
	// Timeout bounds dialing and handshakes (defaults to 15s).
	Timeout time.Duration
}

// ParseVLESSURI parses a standard vless:// share URI into VLESSWSConfig.
func ParseVLESSURI(raw string) (VLESSWSConfig, error) {
	raw = strings.TrimSpace(raw)
	if !strings.HasPrefix(strings.ToLower(raw), "vless://") {
		return VLESSWSConfig{}, errors.New("URI must start with vless://")
	}
	u, err := url.Parse(raw)
	if err != nil {
		return VLESSWSConfig{}, fmt.Errorf("invalid vless URI: %w", err)
	}
	uuidStr := ""
	if u.User != nil {
		uuidStr = strings.TrimSpace(u.User.Username())
	}
	if _, err := ParseUUID(uuidStr); err != nil {
		return VLESSWSConfig{}, err
	}
	addr := strings.TrimSpace(u.Hostname())
	port := 443
	if p := strings.TrimSpace(u.Port()); p != "" {
		v, err := strconv.Atoi(p)
		if err != nil || v < 1 || v > 65535 {
			return VLESSWSConfig{}, fmt.Errorf("invalid port %q", p)
		}
		port = v
	}
	q := u.Query()
	host := strings.TrimSpace(q.Get("host"))
	sni := strings.TrimSpace(q.Get("sni"))
	if host == "" {
		host = sni
	}
	if host == "" {
		host = addr
	}
	path := strings.TrimSpace(q.Get("path"))
	if path == "" {
		path = "/"
	}
	if !strings.HasPrefix(path, "/") {
		path = "/" + path
	}
	fp := strings.ToLower(strings.TrimSpace(q.Get("fp")))
	switch fp {
	case "", "chrome", "firefox", "random", "go":
	default:
		fp = "chrome"
	}
	if fp == "" {
		fp = "chrome"
	}
	cfg := VLESSWSConfig{
		Address:     addr,
		Port:        port,
		Host:        host,
		UUID:        uuidStr,
		Path:        path,
		Fragment:    hellosplit.SNI,
		Fingerprint: fp,
	}
	if err := cfg.Validate(); err != nil {
		return VLESSWSConfig{}, err
	}
	return cfg, nil
}

// Validate checks that cfg has the required fields for dialing.
func (c VLESSWSConfig) Validate() error {
	if strings.TrimSpace(c.Host) == "" && strings.TrimSpace(c.Address) == "" {
		return errors.New("worker host or address is required")
	}
	if _, err := ParseUUID(c.UUID); err != nil {
		return err
	}
	if c.Port < 0 || c.Port > 65535 {
		return fmt.Errorf("invalid port %d", c.Port)
	}
	if c.Fragment != "" && !hellosplit.Valid(c.Fragment) {
		return fmt.Errorf("invalid fragment mode %q", c.Fragment)
	}
	switch strings.ToLower(strings.TrimSpace(c.Fingerprint)) {
	case "", "chrome", "firefox", "random", "go":
	default:
		return fmt.Errorf("invalid fingerprint %q", c.Fingerprint)
	}
	return nil
}

func (c VLESSWSConfig) normalized() (VLESSWSConfig, [16]byte, error) {
	if err := c.Validate(); err != nil {
		return VLESSWSConfig{}, [16]byte{}, err
	}
	id, err := ParseUUID(c.UUID)
	if err != nil {
		return VLESSWSConfig{}, [16]byte{}, err
	}
	c.Host = strings.TrimSpace(c.Host)
	c.Address = strings.TrimSpace(c.Address)
	if c.Host == "" {
		c.Host = c.Address
	}
	if c.Address == "" {
		c.Address = c.Host
	}
	if c.Port == 0 {
		c.Port = 443
	}
	c.Path = strings.TrimSpace(c.Path)
	if c.Path == "" {
		c.Path = "/"
	}
	if !strings.HasPrefix(c.Path, "/") {
		c.Path = "/" + c.Path
	}
	c.Fragment = strings.ToLower(strings.TrimSpace(c.Fragment))
	if c.Fragment == "" || c.Fragment == hellosplit.Auto {
		c.Fragment = hellosplit.SNI
	}
	c.Fingerprint = strings.ToLower(strings.TrimSpace(c.Fingerprint))
	if c.Fingerprint == "" {
		c.Fingerprint = "chrome"
	}
	if c.Timeout <= 0 {
		c.Timeout = 15 * time.Second
	}
	return c, id, nil
}

// ParseUUID parses a canonical 36-char or 32-char hex UUID into 16 bytes.
func ParseUUID(s string) ([16]byte, error) {
	var out [16]byte
	clean := strings.ReplaceAll(strings.TrimSpace(s), "-", "")
	if len(clean) != 32 {
		return out, errors.New("invalid UUID length")
	}
	b, err := hex.DecodeString(clean)
	if err != nil || len(b) != 16 {
		return out, errors.New("invalid UUID hex")
	}
	copy(out[:], b)
	return out, nil
}

// DialVLESSWS opens a TCP tunnel to target (host:port) over VLESS+WebSocket+uTLS
// with ClientHello fragmentation via hellosplit.
func DialVLESSWS(ctx context.Context, cfg VLESSWSConfig, target string) (net.Conn, error) {
	c, uuid, err := cfg.normalized()
	if err != nil {
		return nil, err
	}
	dstHost, dstPortStr, err := net.SplitHostPort(target)
	if err != nil {
		return nil, fmt.Errorf("invalid target %q: %w", target, err)
	}
	dstPort, err := strconv.Atoi(dstPortStr)
	if err != nil || dstPort < 1 || dstPort > 65535 {
		return nil, fmt.Errorf("invalid target port %q", dstPortStr)
	}

	dialCtx := ctx
	var cancel context.CancelFunc
	if _, hasDeadline := ctx.Deadline(); !hasDeadline {
		dialCtx, cancel = context.WithTimeout(ctx, c.Timeout)
		defer cancel()
	}

	dialAddr := net.JoinHostPort(c.Address, strconv.Itoa(c.Port))
	raw, err := Dialer(c.Timeout).DialContext(dialCtx, "tcp", dialAddr)
	if err != nil {
		return nil, fmt.Errorf("dial worker %s: %w", dialAddr, err)
	}

	wrapped := hellosplit.WrapMode(raw, c.Fragment)
	tlsConn, err := handshakeVLESS(dialCtx, wrapped, c)
	if err != nil {
		_ = raw.Close()
		return nil, fmt.Errorf("worker TLS handshake: %w", err)
	}

	wsConn, err := upgradeWebSocket(dialCtx, tlsConn, c.Host, c.Path)
	if err != nil {
		_ = tlsConn.Close()
		return nil, fmt.Errorf("worker WebSocket upgrade: %w", err)
	}

	hdr, err := buildVLESSHeader(uuid, 0x01, dstHost, uint16(dstPort))
	if err != nil {
		_ = wsConn.Close()
		return nil, err
	}
	return &vlessConn{
		ws:     wsConn,
		header: hdr,
	}, nil
}

func handshakeVLESS(ctx context.Context, raw net.Conn, c VLESSWSConfig) (net.Conn, error) {
	if c.Fingerprint == "go" {
		conn := tls.Client(raw, &tls.Config{
			ServerName:         c.Host,
			RootCAs:            c.RootCAs,
			InsecureSkipVerify: c.InsecureSkipVerify,
			MinVersion:         tls.VersionTLS12,
			NextProtos:         []string{"http/1.1"},
		})
		if err := conn.HandshakeContext(ctx); err != nil {
			return nil, err
		}
		return conn, nil
	}
	if c.Fingerprint == "firefox" && !c.InsecureSkipVerify {
		return firefoxtls.Handshake(ctx, raw, c.Host, c.RootCAs, nil, "http/1.1")
	}
	helloID := utls.HelloChrome_Auto
	switch c.Fingerprint {
	case "firefox":
		helloID = utls.HelloFirefox_Auto
	case "random":
		helloID = utls.HelloRandomizedALPN
	}
	spec, err := utls.UTLSIdToSpec(helloID)
	if err != nil {
		return nil, err
	}
	// Force ALPN to http/1.1 so Cloudflare/CDN edges do not negotiate h2
	// before the HTTP/1.1 WebSocket Upgrade request.
	alpnSet := false
	for _, ext := range spec.Extensions {
		if alpn, ok := ext.(*utls.ALPNExtension); ok {
			alpn.AlpnProtocols = []string{"http/1.1"}
			alpnSet = true
		}
	}
	if !alpnSet {
		spec.Extensions = append(spec.Extensions, &utls.ALPNExtension{AlpnProtocols: []string{"http/1.1"}})
	}
	u := utls.UClient(raw, &utls.Config{
		ServerName:         c.Host,
		RootCAs:            c.RootCAs,
		InsecureSkipVerify: c.InsecureSkipVerify,
		OmitEmptyPsk:       true,
	}, utls.HelloCustom)
	if err := u.ApplyPreset(&spec); err != nil {
		return nil, err
	}
	if err := u.HandshakeContext(ctx); err != nil {
		return nil, err
	}
	return u, nil
}

func buildVLESSHeader(uuid [16]byte, cmd byte, host string, port uint16) ([]byte, error) {
	var b []byte
	b = append(b, 0x00)      // version 0
	b = append(b, uuid[:]...) // 16-byte UUID
	b = append(b, 0x00)      // addons length 0
	b = append(b, cmd)       // 0x01 TCP, 0x02 UDP
	b = binary.BigEndian.AppendUint16(b, port)
	if ip, err := netip.ParseAddr(host); err == nil {
		ip = ip.Unmap()
		if ip.Is4() {
			b = append(b, 0x01)
			a4 := ip.As4()
			b = append(b, a4[:]...)
		} else {
			b = append(b, 0x03)
			a16 := ip.As16()
			b = append(b, a16[:]...)
		}
		return b, nil
	}
	if len(host) == 0 || len(host) > 255 {
		return nil, fmt.Errorf("invalid target host length %d", len(host))
	}
	b = append(b, 0x02, byte(len(host)))
	b = append(b, host...)
	return b, nil
}

type vlessConn struct {
	ws *wsStreamConn

	writeMu    sync.Mutex
	header     []byte
	headerSent bool

	readMu   sync.Mutex
	respRead bool
	readBuf  []byte
}

func (c *vlessConn) Write(p []byte) (int, error) {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()
	if !c.headerSent {
		frame := make([]byte, 0, len(c.header)+len(p))
		frame = append(frame, c.header...)
		frame = append(frame, p...)
		if err := c.ws.writeBinary(frame); err != nil {
			return 0, err
		}
		c.headerSent = true
		c.header = nil
		return len(p), nil
	}
	if err := c.ws.writeBinary(p); err != nil {
		return 0, err
	}
	return len(p), nil
}

func (c *vlessConn) Read(p []byte) (int, error) {
	c.readMu.Lock()
	defer c.readMu.Unlock()
	if len(c.readBuf) > 0 {
		n := copy(p, c.readBuf)
		c.readBuf = c.readBuf[n:]
		return n, nil
	}
	for {
		msg, err := c.ws.readBinary()
		if err != nil {
			return 0, err
		}
		if !c.respRead {
			if len(msg) < 2 {
				return 0, errors.New("short VLESS response header")
			}
			if msg[0] != 0x00 {
				return 0, fmt.Errorf("unexpected VLESS response version %d", msg[0])
			}
			addonLen := int(msg[1])
			if len(msg) < 2+addonLen {
				return 0, errors.New("truncated VLESS response addons")
			}
			c.respRead = true
			msg = msg[2+addonLen:]
			if len(msg) == 0 {
				continue
			}
		}
		n := copy(p, msg)
		if n < len(msg) {
			c.readBuf = append(c.readBuf[:0], msg[n:]...)
		}
		return n, nil
	}
}

func (c *vlessConn) Close() error                       { return c.ws.Close() }
func (c *vlessConn) LocalAddr() net.Addr                { return c.ws.conn.LocalAddr() }
func (c *vlessConn) RemoteAddr() net.Addr               { return c.ws.conn.RemoteAddr() }
func (c *vlessConn) SetDeadline(t time.Time) error      { return c.ws.conn.SetDeadline(t) }
func (c *vlessConn) SetReadDeadline(t time.Time) error  { return c.ws.conn.SetReadDeadline(t) }
func (c *vlessConn) SetWriteDeadline(t time.Time) error { return c.ws.conn.SetWriteDeadline(t) }

// wsStreamConn is a minimal RFC 6455 WebSocket client connection over conn.
type wsStreamConn struct {
	conn    net.Conn
	br      *bufio.Reader
	writeMu sync.Mutex
}

func upgradeWebSocket(ctx context.Context, conn net.Conn, host, path string) (*wsStreamConn, error) {
	if deadline, ok := ctx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
		defer func() { _ = conn.SetDeadline(time.Time{}) }()
	}
	var keyBytes [16]byte
	if _, err := rand.Read(keyBytes[:]); err != nil {
		return nil, err
	}
	wsKey := base64.StdEncoding.EncodeToString(keyBytes[:])

	var req strings.Builder
	req.WriteString("GET ")
	req.WriteString(path)
	req.WriteString(" HTTP/1.1\r\n")
	req.WriteString("Host: ")
	req.WriteString(host)
	req.WriteString("\r\n")
	req.WriteString("Upgrade: websocket\r\n")
	req.WriteString("Connection: Upgrade\r\n")
	req.WriteString("Sec-WebSocket-Key: ")
	req.WriteString(wsKey)
	req.WriteString("\r\n")
	req.WriteString("Sec-WebSocket-Version: 13\r\n")
	req.WriteString("User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36\r\n\r\n")

	if _, err := io.WriteString(conn, req.String()); err != nil {
		return nil, err
	}

	br := bufio.NewReader(conn)
	resp, err := http.ReadResponse(br, &http.Request{Method: http.MethodGet})
	if err != nil {
		return nil, err
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusSwitchingProtocols {
		return nil, fmt.Errorf("unexpected HTTP status %s", resp.Status)
	}
	h := sha1.New()
	_, _ = io.WriteString(h, wsKey+wsGUID)
	expectedAccept := base64.StdEncoding.EncodeToString(h.Sum(nil))
	if got := strings.TrimSpace(resp.Header.Get("Sec-WebSocket-Accept")); got != expectedAccept {
		return nil, errors.New("invalid Sec-WebSocket-Accept header")
	}
	return &wsStreamConn{conn: conn, br: br}, nil
}

func (w *wsStreamConn) writeBinary(payload []byte) error {
	return w.writeFrame(0x02, payload)
}

func (w *wsStreamConn) writeFrame(opcode byte, payload []byte) error {
	w.writeMu.Lock()
	defer w.writeMu.Unlock()

	var mask [4]byte
	if _, err := rand.Read(mask[:]); err != nil {
		return err
	}
	n := len(payload)
	hdr := make([]byte, 0, 14)
	hdr = append(hdr, 0x80|opcode) // FIN=1
	switch {
	case n < 126:
		hdr = append(hdr, 0x80|byte(n))
	case n <= 0xffff:
		hdr = append(hdr, 0x80|126)
		hdr = binary.BigEndian.AppendUint16(hdr, uint16(n))
	default:
		hdr = append(hdr, 0x80|127)
		hdr = binary.BigEndian.AppendUint64(hdr, uint64(n))
	}
	hdr = append(hdr, mask[:]...)

	frame := make([]byte, len(hdr)+n)
	copy(frame, hdr)
	for i := 0; i < n; i++ {
		frame[len(hdr)+i] = payload[i] ^ mask[i%4]
	}
	_, err := w.conn.Write(frame)
	return err
}

func (w *wsStreamConn) readBinary() ([]byte, error) {
	var assembled []byte
	for {
		var hdr [2]byte
		if _, err := io.ReadFull(w.br, hdr[:]); err != nil {
			return nil, err
		}
		fin := hdr[0]&0x80 != 0
		opcode := hdr[0] & 0x0f
		masked := hdr[1]&0x80 != 0
		length := uint64(hdr[1] & 0x7f)
		switch length {
		case 126:
			var ext [2]byte
			if _, err := io.ReadFull(w.br, ext[:]); err != nil {
				return nil, err
			}
			length = uint64(binary.BigEndian.Uint16(ext[:]))
		case 127:
			var ext [8]byte
			if _, err := io.ReadFull(w.br, ext[:]); err != nil {
				return nil, err
			}
			length = binary.BigEndian.Uint64(ext[:])
		}
		if length > 16<<20 {
			return nil, errors.New("WebSocket frame too large")
		}
		var mask [4]byte
		if masked {
			if _, err := io.ReadFull(w.br, mask[:]); err != nil {
				return nil, err
			}
		}
		payload := make([]byte, length)
		if _, err := io.ReadFull(w.br, payload); err != nil {
			return nil, err
		}
		if masked {
			for i := range payload {
				payload[i] ^= mask[i%4]
			}
		}
		switch opcode {
		case 0x08: // close
			return nil, io.EOF
		case 0x09: // ping
			_ = w.writeFrame(0x0a, payload)
			continue
		case 0x0a: // pong
			continue
		case 0x00, 0x01, 0x02:
			assembled = append(assembled, payload...)
			if fin {
				return assembled, nil
			}
		default:
			return nil, fmt.Errorf("unsupported WebSocket opcode %d", opcode)
		}
	}
}

func (w *wsStreamConn) Close() error {
	_ = w.writeFrame(0x08, nil)
	return w.conn.Close()
}

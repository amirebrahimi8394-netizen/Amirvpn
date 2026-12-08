package egress

import (
	"bufio"
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha1"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/binary"
	"io"
	"math/big"
	"net"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/amirvpn/amirvpn/core/internal/hellosplit"
)

func TestParseVLESSURI(t *testing.T) {
	uri := "vless://11111111-2222-3333-4444-555555555555@104.16.132.229:443?encryption=none&security=tls&sni=my-worker.workers.dev&fp=chrome&type=ws&host=my-worker.workers.dev&path=%2F%3Fed%3D2048#AmirWorker"
	cfg, err := ParseVLESSURI(uri)
	if err != nil {
		t.Fatalf("ParseVLESSURI: %v", err)
	}
	if cfg.Address != "104.16.132.229" || cfg.Port != 443 || cfg.Host != "my-worker.workers.dev" {
		t.Fatalf("unexpected cfg: %+v", cfg)
	}
	if cfg.Path != "/?ed=2048" {
		t.Fatalf("path = %q, want /?ed=2048", cfg.Path)
	}
	if cfg.Fingerprint != "chrome" || cfg.Fragment != hellosplit.SNI {
		t.Fatalf("fp=%q frag=%q", cfg.Fingerprint, cfg.Fragment)
	}

	if _, err := ParseVLESSURI("https://example.com"); err == nil {
		t.Fatal("expected error for non-vless URI")
	}
	if _, err := ParseVLESSURI("vless://bad-uuid@104.16.132.229:443"); err == nil {
		t.Fatal("expected error for invalid UUID")
	}
}

func TestBuildVLESSHeader(t *testing.T) {
	id, err := ParseUUID("11111111-2222-3333-4444-555555555555")
	if err != nil {
		t.Fatalf("ParseUUID: %v", err)
	}
	hDomain, err := buildVLESSHeader(id, 0x01, "example.com", 443)
	if err != nil {
		t.Fatalf("domain header: %v", err)
	}
	if hDomain[0] != 0x00 || hDomain[18] != 0x01 || binary.BigEndian.Uint16(hDomain[19:21]) != 443 || hDomain[21] != 0x02 {
		t.Fatalf("unexpected domain header bytes: %x", hDomain)
	}
	hIP4, err := buildVLESSHeader(id, 0x01, "1.1.1.1", 80)
	if err != nil {
		t.Fatalf("ipv4 header: %v", err)
	}
	if hIP4[21] != 0x01 || !bytes.Equal(hIP4[22:26], []byte{1, 1, 1, 1}) {
		t.Fatalf("unexpected ipv4 header bytes: %x", hIP4)
	}
}

func TestDialVLESSWSRoundTrip(t *testing.T) {
	cert, pool := selfSignedCert(t, "worker.example.dev")
	ln, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
		Certificates: []tls.Certificate{cert},
		NextProtos:   []string{"http/1.1"},
	})
	if err != nil {
		t.Fatalf("tls.Listen: %v", err)
	}
	defer ln.Close()

	const wantUUID = "11111111-2222-3333-4444-555555555555"
	uuidBytes, _ := ParseUUID(wantUUID)

	serverErr := make(chan error, 1)
	go func() {
		conn, err := ln.Accept()
		if err != nil {
			serverErr <- err
			return
		}
		defer conn.Close()
		br := bufio.NewReader(conn)
		req, err := http.ReadRequest(br)
		if err != nil {
			serverErr <- err
			return
		}
		if req.Host != "worker.example.dev" || req.URL.RequestURI() != "/ws?ed=2048" {
			serverErr <- io.ErrUnexpectedEOF
			return
		}
		key := req.Header.Get("Sec-WebSocket-Key")
		h := sha1.New()
		_, _ = io.WriteString(h, key+wsGUID)
		accept := base64.StdEncoding.EncodeToString(h.Sum(nil))
		_, _ = io.WriteString(conn, "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: "+accept+"\r\n\r\n")

		ws := &wsStreamConn{conn: conn, br: br}
		first, err := ws.readBinary()
		if err != nil {
			serverErr <- err
			return
		}
		if len(first) < 22 || first[0] != 0x00 || !bytes.Equal(first[1:17], uuidBytes[:]) {
			serverErr <- io.ErrUnexpectedEOF
			return
		}
		// Skip VLESS header (version 1 + uuid 16 + addons 1 + cmd 1 + port 2 + atype 1 + domainLen 1 + domain)
		domLen := int(first[22])
		payload := first[23+domLen:]
		// Send VLESS response header (0x00, 0x00) + echoed payload as unmasked server frame.
		resp := append([]byte{0x00, 0x00}, payload...)
		hdr := []byte{0x82, byte(len(resp))}
		if _, err := conn.Write(append(hdr, resp...)); err != nil {
			serverErr <- err
			return
		}
		serverErr <- nil
	}()

	_, portStr, _ := net.SplitHostPort(ln.Addr().String())
	port, _ := strconv.Atoi(portStr)

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, err := DialVLESSWS(ctx, VLESSWSConfig{
		Address:     "127.0.0.1",
		Port:        port,
		Host:        "worker.example.dev",
		UUID:        wantUUID,
		Path:        "/ws?ed=2048",
		Fragment:    hellosplit.SNI,
		Fingerprint: "chrome",
		RootCAs:     pool,
	}, "example.com:443")
	if err != nil {
		t.Fatalf("DialVLESSWS: %v", err)
	}
	defer conn.Close()

	wantMsg := []byte("hello-amirvpn-worker")
	if _, err := conn.Write(wantMsg); err != nil {
		t.Fatalf("Write: %v", err)
	}
	got := make([]byte, len(wantMsg))
	if _, err := io.ReadFull(conn, got); err != nil {
		t.Fatalf("ReadFull: %v", err)
	}
	if !bytes.Equal(got, wantMsg) {
		t.Fatalf("echo = %q, want %q", got, wantMsg)
	}
	if err := <-serverErr; err != nil {
		t.Fatalf("server error: %v", err)
	}
}

func selfSignedCert(t *testing.T, dnsName string) (tls.Certificate, *x509.CertPool) {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("GenerateKey: %v", err)
	}
	tmpl := &x509.Certificate{
		SerialNumber: big.NewInt(1),
		Subject:      pkix.Name{CommonName: dnsName},
		NotBefore:    time.Now().Add(-time.Hour),
		NotAfter:     time.Now().Add(time.Hour),
		KeyUsage:     x509.KeyUsageDigitalSignature | x509.KeyUsageKeyEncipherment,
		ExtKeyUsage:  []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
		DNSNames:     []string{dnsName},
	}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &key.PublicKey, key)
	if err != nil {
		t.Fatalf("CreateCertificate: %v", err)
	}
	parsed, err := x509.ParseCertificate(der)
	if err != nil {
		t.Fatalf("ParseCertificate: %v", err)
	}
	pool := x509.NewCertPool()
	pool.AddCert(parsed)
	return tls.Certificate{Certificate: [][]byte{der}, PrivateKey: key}, pool
}

// Keep strings import used when assertions expand.
var _ = strings.TrimSpace

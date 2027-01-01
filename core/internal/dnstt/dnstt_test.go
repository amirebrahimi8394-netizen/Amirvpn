package dnstt

import (
	"bytes"
	"context"
	"crypto/rand"
	"net"
	"strings"
	"testing"
	"time"

	"golang.org/x/crypto/blake2s"
	"golang.org/x/crypto/chacha20poly1305"
	"golang.org/x/crypto/curve25519"
	"golang.org/x/net/dns/dnsmessage"
)

func TestParseURIAndValidate(t *testing.T) {
	t.Parallel()

	pub := strings.Repeat("ab", 32)
	cfg, err := ParseURI("dnstt://" + pub + "@t.example.com?transport=doh&resolver=https://1.1.1.1/dns-query&mtu=1200")
	if err != nil {
		t.Fatalf("ParseURI failed: %v", err)
	}
	if cfg.Domain != "t.example.com" || cfg.PubKey != pub || cfg.Transport != TransportDoH || cfg.MTU != 1200 {
		t.Fatalf("unexpected parsed config: %+v", cfg)
	}

	if _, err := ParseURI("https://example.com"); err == nil {
		t.Fatal("expected error for non-dnstt scheme")
	}
	if _, err := ParseURI("dnstt://shortkey@t.example.com"); err == nil {
		t.Fatal("expected error for invalid pubkey length")
	}
}

func TestDNSQueryNameAndTXTRoundTrip(t *testing.T) {
	t.Parallel()

	payload := []byte("hello-dnstt-emergency-tunnel-payload-0123456789")
	qname, err := EncodeQueryName("t.example.com", payload)
	if err != nil {
		t.Fatalf("EncodeQueryName: %v", err)
	}
	decoded, err := DecodeQueryName(qname, "t.example.com")
	if err != nil {
		t.Fatalf("DecodeQueryName: %v", err)
	}
	if !bytes.Equal(decoded, payload) {
		t.Fatalf("decoded mismatch: got %q, want %q", decoded, payload)
	}

	wire, err := BuildTXTQuery(0x1234, qname, 1232)
	if err != nil {
		t.Fatalf("BuildTXTQuery: %v", err)
	}
	var p dnsmessage.Parser
	hdr, err := p.Start(wire)
	if err != nil || hdr.ID != 0x1234 {
		t.Fatalf("unexpected query header: id=%x err=%v", hdr.ID, err)
	}

	// Build a matching TXT response and verify ParseTXTResponse.
	name := dnsmessage.MustNewName(qname + ".")
	respMsg := dnsmessage.Message{
		Header: dnsmessage.Header{ID: 0x1234, Response: true, RCode: dnsmessage.RCodeSuccess},
		Questions: []dnsmessage.Question{
			{Name: name, Type: dnsmessage.TypeTXT, Class: dnsmessage.ClassINET},
		},
		Answers: []dnsmessage.Resource{
			{
				Header: dnsmessage.ResourceHeader{
					Name:  name,
					Type:  dnsmessage.TypeTXT,
					Class: dnsmessage.ClassINET,
				},
				Body: &dnsmessage.TXTResource{TXT: []string{"part1-", "part2"}},
			},
		},
	}
	respWire, err := respMsg.Pack()
	if err != nil {
		t.Fatalf("Pack response: %v", err)
	}
	got, err := ParseTXTResponse(respWire)
	if err != nil {
		t.Fatalf("ParseTXTResponse: %v", err)
	}
	if string(got) != "part1-part2" {
		t.Fatalf("TXT response = %q, want %q", string(got), "part1-part2")
	}
}

func TestNoiseNKHandshakeAndTransport(t *testing.T) {
	t.Parallel()

	// Generate server static key pair.
	var sPriv [32]byte
	if _, err := rand.Read(sPriv[:]); err != nil {
		t.Fatal(err)
	}
	sPub, err := curve25519.X25519(sPriv[:], curve25519.Basepoint)
	if err != nil {
		t.Fatal(err)
	}

	initiator, err := NewNoiseInitiator(sPub)
	if err != nil {
		t.Fatalf("NewNoiseInitiator: %v", err)
	}
	msg1, err := initiator.WriteMessage1([]byte("ping"))
	if err != nil {
		t.Fatalf("WriteMessage1: %v", err)
	}

	// Responder side of Noise_NK_25519_ChaChaPoly_BLAKE2s.
	rH := blake2s.Sum256([]byte(noiseProtocolName))
	rCK := rH
	mixHash := func(data []byte) {
		h, _ := blake2s.New256(nil)
		_, _ = h.Write(rH[:])
		_, _ = h.Write(data)
		copy(rH[:], h.Sum(nil))
	}
	mixHash(nil)
	mixHash(sPub)

	re := msg1[:32]
	mixHash(re)
	es, err := curve25519.X25519(sPriv[:], re)
	if err != nil {
		t.Fatal(err)
	}
	var tempK [32]byte
	rCK, tempK = hkdf2(rCK[:], es)
	aead1, _ := chacha20poly1305.New(tempK[:])
	var zeroNonce [12]byte
	pt1, err := aead1.Open(nil, zeroNonce[:], msg1[32:], rH[:])
	if err != nil || string(pt1) != "ping" {
		t.Fatalf("responder decrypt msg1: pt=%q err=%v", pt1, err)
	}
	mixHash(msg1[32:])

	// Responder generates ephemeral key and writes msg2 (<- e, ee).
	var rEPriv [32]byte
	_, _ = rand.Read(rEPriv[:])
	rEPub, err := curve25519.X25519(rEPriv[:], curve25519.Basepoint)
	if err != nil {
		t.Fatal(err)
	}
	mixHash(rEPub)
	ee, err := curve25519.X25519(rEPriv[:], re)
	if err != nil {
		t.Fatal(err)
	}
	rCK, tempK = hkdf2(rCK[:], ee)
	aead2, _ := chacha20poly1305.New(tempK[:])
	ct2 := aead2.Seal(nil, zeroNonce[:], []byte("pong"), rH[:])
	mixHash(ct2)
	msg2 := append(append([]byte(nil), rEPub...), ct2...)

	sendC, recvC, pt2, err := initiator.ReadMessage2(msg2)
	if err != nil || string(pt2) != "pong" {
		t.Fatalf("ReadMessage2: pt=%q err=%v", pt2, err)
	}

	k1, k2 := hkdf2(rCK[:], nil)
	respRecv := newNoiseCipher(k1)
	respSend := newNoiseCipher(k2)

	ct, err := sendC.Encrypt(nil, []byte("secret-tunnel-data"))
	if err != nil {
		t.Fatal(err)
	}
	got, err := respRecv.Decrypt(nil, ct)
	if err != nil || string(got) != "secret-tunnel-data" {
		t.Fatalf("initiator->responder decrypt: got=%q err=%v", got, err)
	}

	ctBack, err := respSend.Encrypt(nil, []byte("reply-data"))
	if err != nil {
		t.Fatal(err)
	}
	gotBack, err := recvC.Decrypt(nil, ctBack)
	if err != nil || string(gotBack) != "reply-data" {
		t.Fatalf("responder->initiator decrypt: got=%q err=%v", gotBack, err)
	}
}

func TestScanResolversLocalUDP(t *testing.T) {
	t.Parallel()

	pc, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("ListenPacket: %v", err)
	}
	defer pc.Close()

	go func() {
		buf := make([]byte, 2048)
		for {
			n, addr, err := pc.ReadFrom(buf)
			if err != nil {
				return
			}
			var p dnsmessage.Parser
			hdr, err := p.Start(buf[:n])
			if err != nil {
				continue
			}
			q, err := p.Question()
			if err != nil {
				continue
			}
			resp := dnsmessage.Message{
				Header:    dnsmessage.Header{ID: hdr.ID, Response: true, RCode: dnsmessage.RCodeSuccess},
				Questions: []dnsmessage.Question{q},
			}
			if wire, err := resp.Pack(); err == nil {
				_, _ = pc.WriteTo(wire, addr)
			}
		}
	}()

	results := ScanResolvers(context.Background(), "t.example.com", []ResolverCandidate{
		{Resolver: pc.LocalAddr().String(), Transport: TransportUDP, Label: "Local Test"},
	}, 2*time.Second)
	if len(results) != 1 || !results[0].OK {
		t.Fatalf("expected local UDP resolver scan to succeed, got %+v", results)
	}
	if best, ok := BestResolver(results); !ok || best.Resolver != pc.LocalAddr().String() {
		t.Fatalf("unexpected best resolver: %+v ok=%v", best, ok)
	}
}

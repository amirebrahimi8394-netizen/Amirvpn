package egress

import (
	"bytes"
	"net"
	"testing"
	"time"
)

func TestNoisePacketConnInjectsBeforeFirstWrite(t *testing.T) {
	srv, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen server: %v", err)
	}
	defer srv.Close()

	cliRaw, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen client: %v", err)
	}
	defer cliRaw.Close()

	cfg := NoiseConfig{
		Enabled: true,
		Count:   3,
		MinSize: 32,
		MaxSize: 64,
		Delay:   2 * time.Millisecond,
	}
	cli := NewNoisePacketConn(cliRaw, cfg)

	payload := []byte("real-quic-initial-payload")
	if _, err := cli.WriteTo(payload, srv.LocalAddr()); err != nil {
		t.Fatalf("first write: %v", err)
	}
	// Second write should NOT inject more noise.
	payload2 := []byte("second-packet")
	if _, err := cli.WriteTo(payload2, srv.LocalAddr()); err != nil {
		t.Fatalf("second write: %v", err)
	}

	_ = srv.SetReadDeadline(time.Now().Add(2 * time.Second))
	var received [][]byte
	buf := make([]byte, 2048)
	for i := 0; i < cfg.Count+2; i++ {
		n, _, err := srv.ReadFrom(buf)
		if err != nil {
			t.Fatalf("read packet %d: %v", i, err)
		}
		pkt := append([]byte(nil), buf[:n]...)
		received = append(received, pkt)
	}

	// First cfg.Count packets must be noise with sizes in [MinSize, MaxSize].
	for i := 0; i < cfg.Count; i++ {
		if len(received[i]) < cfg.MinSize || len(received[i]) > cfg.MaxSize {
			t.Fatalf("noise packet %d size=%d want [%d,%d]", i, len(received[i]), cfg.MinSize, cfg.MaxSize)
		}
		if received[i][0]&0x80 != 0 {
			t.Fatalf("noise packet %d high bit set: 0x%02x", i, received[i][0])
		}
	}
	if !bytes.Equal(received[cfg.Count], payload) {
		t.Fatalf("packet %d = %q, want %q", cfg.Count, received[cfg.Count], payload)
	}
	if !bytes.Equal(received[cfg.Count+1], payload2) {
		t.Fatalf("packet %d = %q, want %q", cfg.Count+1, received[cfg.Count+1], payload2)
	}
}

func TestNoiseConfigNormalize(t *testing.T) {
	c := (NoiseConfig{Enabled: true, Count: 99, MinSize: 1, MaxSize: 5000, Delay: time.Second}).Normalize()
	if c.Count != 16 || c.MinSize != 40 || c.MaxSize != 1200 || c.Delay != 200*time.Millisecond {
		t.Fatalf("unexpected normalized config: %+v", c)
	}
}

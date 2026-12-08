package egress

import (
	"crypto/rand"
	"encoding/binary"
	"net"
	"net/netip"
	"sync"
	"time"
)

// NoiseConfig controls UDP noise packet injection before the first real
// datagram (such as a QUIC/MASQUE Initial packet) to evade stateful DPI
// filters that fingerprint the initial handshake packet.
type NoiseConfig struct {
	Enabled bool
	Count   int
	MinSize int
	MaxSize int
	Delay   time.Duration
}

// DefaultNoiseConfig returns conservative UDP noise defaults tuned for
// restrictive networks.
func DefaultNoiseConfig() NoiseConfig {
	return NoiseConfig{
		Enabled: true,
		Count:   3,
		MinSize: 40,
		MaxSize: 120,
		Delay:   15 * time.Millisecond,
	}
}

// Normalize clamps noise parameters into safe bounds.
func (c NoiseConfig) Normalize() NoiseConfig {
	if c.Count <= 0 {
		c.Count = 3
	}
	if c.Count > 16 {
		c.Count = 16
	}
	if c.MinSize < 16 {
		c.MinSize = 40
	}
	if c.MinSize > 1200 {
		c.MinSize = 1200
	}
	if c.MaxSize < c.MinSize {
		c.MaxSize = max(c.MinSize, 120)
	}
	if c.MaxSize > 1200 {
		c.MaxSize = 1200
	}
	if c.Delay < 0 {
		c.Delay = 0
	}
	if c.Delay > 200*time.Millisecond {
		c.Delay = 200 * time.Millisecond
	}
	return c
}

// NoisePacketConn wraps a net.PacketConn and injects random UDP noise packets
// before the first outgoing datagram to each peer address.
type NoisePacketConn struct {
	net.PacketConn
	cfg NoiseConfig

	mu     sync.Mutex
	primed map[string]bool
}

// NewNoisePacketConn wraps pc with UDP noise injection. When cfg.Enabled is
// false, the returned wrapper forwards writes untouched.
func NewNoisePacketConn(pc net.PacketConn, cfg NoiseConfig) *NoisePacketConn {
	return &NoisePacketConn{
		PacketConn: pc,
		cfg:        cfg.Normalize(),
		primed:     make(map[string]bool),
	}
}

// ListenUDPWithNoise opens an egress-bound UDP socket for dst and wraps it in
// a NoisePacketConn when cfg.Enabled is true.
func ListenUDPWithNoise(dst netip.Addr, cfg NoiseConfig) (net.PacketConn, error) {
	uc, err := ListenUDP(dst)
	if err != nil {
		return nil, err
	}
	if !cfg.Enabled {
		return uc, nil
	}
	return NewNoisePacketConn(uc, cfg), nil
}

// WriteTo sends noise packets before the first datagram to addr when enabled.
func (n *NoisePacketConn) WriteTo(p []byte, addr net.Addr) (int, error) {
	if n.cfg.Enabled && addr != nil {
		key := addr.String()
		n.mu.Lock()
		already := n.primed[key]
		if !already {
			n.primed[key] = true
		}
		n.mu.Unlock()
		if !already {
			n.sendNoise(addr)
		}
	}
	return n.PacketConn.WriteTo(p, addr)
}

func (n *NoisePacketConn) sendNoise(addr net.Addr) {
	span := n.cfg.MaxSize - n.cfg.MinSize + 1
	buf := make([]byte, n.cfg.MaxSize)
	for i := 0; i < n.cfg.Count; i++ {
		size := n.cfg.MinSize
		if span > 1 {
			size += int(randUint32() % uint32(span))
		}
		if _, err := rand.Read(buf[:size]); err != nil {
			continue
		}
		// Ensure the first byte does not look like a QUIC long header (0xc0..0xff)
		// so DPI sees non-QUIC noise before the real Initial packet.
		buf[0] &= 0x7f
		_, _ = n.PacketConn.WriteTo(buf[:size], addr)
		if n.cfg.Delay > 0 && i+1 < n.cfg.Count {
			time.Sleep(n.cfg.Delay)
		}
	}
}

func randUint32() uint32 {
	var b [4]byte
	_, _ = rand.Read(b[:])
	return binary.BigEndian.Uint32(b[:])
}

package proxy

import (
	"context"
	"net"
	"time"

	"github.com/amirvpn/amirvpn/core/internal/egress"
)

// TunnelOpenerCloser is an alternate standalone upstream session (such as
// Direct WARP MASQUE or Cloudflare Worker VLESS+WS) that does not use
// Mozilla proxy passes.
type TunnelOpenerCloser interface {
	OpenTunnel(authority string) (net.Conn, error)
	Close() error
}

// WorkerSession opens TCP tunnels through a Cloudflare Worker/Pages
// VLESS+WebSocket endpoint with uTLS and ClientHello fragmentation.
type WorkerSession struct {
	cfg     egress.VLESSWSConfig
	timeout time.Duration
}

// NewWorkerSession returns a standalone Worker/Pages VLESS+WS session.
func NewWorkerSession(cfg egress.VLESSWSConfig, timeout time.Duration) *WorkerSession {
	if timeout <= 0 {
		timeout = 20 * time.Second
	}
	return &WorkerSession{cfg: cfg, timeout: timeout}
}

func (s *WorkerSession) OpenTunnel(authority string) (net.Conn, error) {
	ctx, cancel := context.WithTimeout(context.Background(), s.timeout)
	defer cancel()
	return egress.DialVLESSWS(ctx, s.cfg, authority)
}

func (s *WorkerSession) Close() error { return nil }

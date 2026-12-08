package warp

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/quic-go/quic-go"
	"github.com/quic-go/quic-go/http3"

	"github.com/amirvpn/amirvpn/core/internal/egress"
	"github.com/amirvpn/amirvpn/core/internal/logx"
	"github.com/amirvpn/amirvpn/core/internal/securefile"
)

const nativeIdentityFile = "native-identity.json"

// DirectAvailable reports whether the built-in Go WARP MASQUE+Noise engine
// is available (always true in this build).
func DirectAvailable() bool { return true }

// DirectConfig configures a standalone direct WARP MASQUE+Noise session.
type DirectConfig struct {
	DataDir  string
	Endpoint string
	Noise    egress.NoiseConfig
	Timeout  time.Duration
	// ScanProbe optionally overrides the scanner probe (for tests).
	ScanProbe func(ctx context.Context, endpoint string, noise egress.NoiseConfig) (time.Duration, error)
	// TLSConfig optionally overrides TLS settings (for tests).
	TLSConfig *tls.Config
}

// NativeIdentity stores the local ECDSA keypair and optional device metadata
// for the built-in Go WARP MASQUE client. Private keys are written with
// owner-only permissions and never logged.
type NativeIdentity struct {
	PrivateKeyPEM string    `json:"private_key_pem"`
	CreatedAt     time.Time `json:"created_at"`
}

// LoadOrCreateIdentity loads or generates a native ECDSA P-256 identity in dir.
func LoadOrCreateIdentity(dir string) (*NativeIdentity, error) {
	if dir == "" {
		return nil, errors.New("warp data directory is empty")
	}
	path := filepath.Join(dir, nativeIdentityFile)
	if data, err := os.ReadFile(path); err == nil && len(data) > 0 {
		var id NativeIdentity
		if err := json.Unmarshal(data, &id); err == nil && id.PrivateKeyPEM != "" {
			return &id, nil
		}
	}
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		return nil, fmt.Errorf("generating WARP identity key: %w", err)
	}
	der, err := x509.MarshalECPrivateKey(key)
	if err != nil {
		return nil, fmt.Errorf("marshaling WARP identity key: %w", err)
	}
	id := &NativeIdentity{
		PrivateKeyPEM: string(pem.EncodeToMemory(&pem.Block{Type: "EC PRIVATE KEY", Bytes: der})),
		CreatedAt:     time.Now().UTC(),
	}
	if err := securefile.EnsurePrivateDir(dir); err != nil {
		return nil, err
	}
	raw, err := json.MarshalIndent(id, "", "  ")
	if err != nil {
		return nil, err
	}
	if err := securefile.WritePrivate(path, append(raw, '\n')); err != nil {
		return nil, err
	}
	return id, nil
}

// DirectSession is a standalone QUIC + HTTP/3 MASQUE tunnel to a scanned
// Cloudflare edge endpoint with optional UDP Noise packets.
type DirectSession struct {
	endpoint  string
	latencyMS int64
	noise     egress.NoiseConfig
	timeout   time.Duration

	conn      *quic.Conn
	pktConn   net.PacketConn
	rt        *http3.Transport
	closeOnce sync.Once
	closeErr  error
}

// ConnectDirect scans for the fastest healthy Cloudflare endpoint (unless
// cfg.Endpoint is pinned) and opens a QUIC/HTTP3 MASQUE session over an
// egress-bound UDP socket with optional Noise packet injection.
func ConnectDirect(ctx context.Context, cfg DirectConfig) (*DirectSession, error) {
	if cfg.DataDir != "" {
		if _, err := LoadOrCreateIdentity(cfg.DataDir); err != nil {
			logx.Warn("WARP direct identity init failed err=%s", logx.Err(err))
		}
	}
	timeout := cfg.Timeout
	if timeout <= 0 {
		timeout = 15 * time.Second
	}
	noise := cfg.Noise
	if noise.Enabled {
		noise = noise.Normalize()
	}

	endpoint := cfg.Endpoint
	var latencyMS int64
	if endpoint == "" {
		scanCtx, cancel := context.WithTimeout(ctx, min(timeout, 8*time.Second))
		results := ScanEndpoints(scanCtx, ScanOptions{
			Sample:      10,
			Concurrency: 6,
			Timeout:     2500 * time.Millisecond,
			Noise:       noise,
			Probe:       cfg.ScanProbe,
		})
		cancel()
		best, ok := BestEndpoint(results)
		if !ok {
			return nil, errors.New("no reachable Cloudflare WARP endpoint found during scan")
		}
		endpoint = best.Endpoint
		latencyMS = best.LatencyMS
		logx.Info("WARP direct scanner selected endpoint=%s latency_ms=%d noise=%v", endpoint, latencyMS, noise.Enabled)
	}

	ap, err := netip.ParseAddrPort(endpoint)
	if err != nil {
		return nil, fmt.Errorf("invalid WARP endpoint %q: %w", endpoint, err)
	}
	pc, err := egress.ListenUDPWithNoise(ap.Addr(), noise)
	if err != nil {
		return nil, fmt.Errorf("open WARP UDP socket: %w", err)
	}

	tlsCfg := cfg.TLSConfig
	if tlsCfg == nil {
		tlsCfg = &tls.Config{
			ServerName: MasqueServerName,
			MinVersion: tls.VersionTLS13,
			NextProtos: []string{"h3"},
		}
	}
	quicCfg := &quic.Config{
		KeepAlivePeriod:   20 * time.Second,
		InitialPacketSize: 1200,
		EnableDatagrams:   true,
	}

	dialCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	udpAddr := &net.UDPAddr{IP: ap.Addr().AsSlice(), Port: int(ap.Port()), Zone: ap.Addr().Zone()}
	start := time.Now()
	qconn, err := quic.Dial(dialCtx, pc, udpAddr, tlsCfg, quicCfg)
	if err != nil {
		_ = pc.Close()
		return nil, fmt.Errorf("WARP MASQUE QUIC dial %s: %w", endpoint, err)
	}
	if latencyMS == 0 {
		latencyMS = max(time.Since(start).Milliseconds(), 1)
	}

	rt := &http3.Transport{
		EnableDatagrams: true,
		Dial: func(_ context.Context, _ string, _ *tls.Config, _ *quic.Config) (*quic.Conn, error) {
			return qconn, nil
		},
	}
	return &DirectSession{
		endpoint:  endpoint,
		latencyMS: latencyMS,
		noise:     noise,
		timeout:   timeout,
		conn:      qconn,
		pktConn:   pc,
		rt:        rt,
	}, nil
}

// Endpoint returns the active Cloudflare edge IP:port.
func (s *DirectSession) Endpoint() string { return s.endpoint }

// LatencyMS returns the measured handshake latency in milliseconds.
func (s *DirectSession) LatencyMS() int64 { return s.latencyMS }

// OpenTunnel opens a TCP tunnel stream to authority (host:port) over the
// active HTTP/3 MASQUE session.
func (s *DirectSession) OpenTunnel(authority string) (net.Conn, error) {
	pr, pw := io.Pipe()
	ctx, cancel := context.WithCancel(context.Background())
	req, err := http.NewRequestWithContext(ctx, http.MethodConnect, "https://"+authority, pr)
	if err != nil {
		cancel()
		_ = pr.Close()
		_ = pw.Close()
		return nil, err
	}
	req.Host = authority
	req.URL.Host = s.endpoint
	resp, err := s.rt.RoundTrip(req)
	if err != nil {
		cancel()
		_ = pr.Close()
		_ = pw.Close()
		return nil, err
	}
	if resp.StatusCode < 200 || resp.StatusCode > 299 {
		cancel()
		_ = resp.Body.Close()
		_ = pr.Close()
		_ = pw.Close()
		return nil, fmt.Errorf("WARP MASQUE CONNECT %s: %s", authority, resp.Status)
	}
	return &masqueStreamConn{
		reader: resp.Body,
		writer: pw,
		cancel: cancel,
		local:  s.conn.LocalAddr(),
		remote: s.conn.RemoteAddr(),
	}, nil
}

// Close closes the HTTP/3 transport, QUIC connection, and underlying UDP socket.
func (s *DirectSession) Close() error {
	s.closeOnce.Do(func() {
		if s.rt != nil {
			_ = s.rt.Close()
		}
		if s.conn != nil {
			s.closeErr = s.conn.CloseWithError(0, "")
		}
		if s.pktConn != nil {
			if err := s.pktConn.Close(); s.closeErr == nil {
				s.closeErr = err
			}
		}
	})
	return s.closeErr
}

type masqueStreamConn struct {
	reader io.ReadCloser
	writer *io.PipeWriter
	cancel context.CancelFunc
	local  net.Addr
	remote net.Addr
}

func (c *masqueStreamConn) Read(p []byte) (int, error)         { return c.reader.Read(p) }
func (c *masqueStreamConn) Write(p []byte) (int, error)        { return c.writer.Write(p) }
func (c *masqueStreamConn) LocalAddr() net.Addr                { return c.local }
func (c *masqueStreamConn) RemoteAddr() net.Addr               { return c.remote }
func (c *masqueStreamConn) SetDeadline(time.Time) error        { return nil }
func (c *masqueStreamConn) SetReadDeadline(time.Time) error    { return nil }
func (c *masqueStreamConn) SetWriteDeadline(time.Time) error   { return nil }
func (c *masqueStreamConn) Close() error {
	c.cancel()
	_ = c.writer.Close()
	return c.reader.Close()
}

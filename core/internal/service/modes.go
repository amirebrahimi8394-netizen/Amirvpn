package service

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/amirvpn/amirvpn/core/internal/config"
	"github.com/amirvpn/amirvpn/core/internal/dnstt"
	"github.com/amirvpn/amirvpn/core/internal/egress"
	"github.com/amirvpn/amirvpn/core/internal/guardian"
	"github.com/amirvpn/amirvpn/core/internal/logx"
	"github.com/amirvpn/amirvpn/core/internal/proxy"
	"github.com/amirvpn/amirvpn/core/internal/warp"
)

var (
	lastWarpEndpointMu sync.RWMutex
	lastWarpEndpoint   string
)

func setLastWarpEndpoint(ep string) {
	lastWarpEndpointMu.Lock()
	lastWarpEndpoint = ep
	lastWarpEndpointMu.Unlock()
}

func getLastWarpEndpoint() string {
	lastWarpEndpointMu.RLock()
	defer lastWarpEndpointMu.RUnlock()
	return lastWarpEndpoint
}

// needsFirefoxAccount reports whether starting the proxy engine requires at
// least one enabled Firefox account. Standalone WARP and Worker modes are
// completely free and do not require any account.
func needsFirefoxAccount(cfg config.Config) bool {
	switch cfg.Network.EffectiveConnectionMode() {
	case config.ModeDNSTT, config.ModeWarp, config.ModeWorker:
		return false
	case config.ModeAuto:
		if cfg.Network.Worker.Configured() {
			return false
		}
		return true
	default:
		return true
	}
}

// activeBackend returns the concrete backend ("fastly", "dnstt", "warp", or
// "worker") that will carry traffic for cfg given whether Firefox accounts exist.
func activeBackend(cfg config.Config, hasAccounts bool) string {
	switch cfg.Network.EffectiveConnectionMode() {
	case config.ModeDNSTT:
		return config.ModeDNSTT
	case config.ModeWorker:
		return config.ModeWorker
	case config.ModeWarp:
		return config.ModeWarp
	case config.ModeFastly:
		return config.ModeFastly
	default: // ModeAuto
		if warpOnly(cfg.Network) {
			return config.ModeWarp
		}
		if hasAccounts {
			return config.ModeFastly
		}
		if cfg.Network.DNSTT.Configured() {
			return config.ModeDNSTT
		}
		if cfg.Network.Worker.Configured() {
			return config.ModeWorker
		}
		return config.ModeWarp
	}
}

func warpNoiseFromConfig(n config.Network) egress.NoiseConfig {
	cfg := egress.NoiseConfig{
		Enabled: n.WarpNoise,
		Count:   n.WarpNoiseCount,
		MinSize: n.WarpNoiseMin,
		MaxSize: n.WarpNoiseMax,
		Delay:   15 * time.Millisecond,
	}
	if !n.WarpNoise && n.WarpNoiseCount == 0 && n.WarpNoiseMin == 0 && n.WarpNoiseMax == 0 {
		// Default to Noise enabled in direct WARP mode.
		return egress.DefaultNoiseConfig()
	}
	return cfg.Normalize()
}

func vlessConfigFromWorker(w config.WorkerConfig) egress.VLESSWSConfig {
	return egress.VLESSWSConfig{
		Address:     strings.TrimSpace(w.Address),
		Port:        w.Port,
		Host:        strings.TrimSpace(w.Host),
		UUID:        strings.TrimSpace(w.UUID),
		Path:        strings.TrimSpace(w.Path),
		Fragment:    strings.TrimSpace(w.Fragment),
		Fingerprint: strings.TrimSpace(w.Fingerprint),
		Timeout:     connectTimeout,
	}
}

// connectWarpDirect establishes a standalone Direct WARP connection (free, no
// Mozilla account required). When the external aether binary is bundled it uses
// connectWarpOnly; otherwise it uses the built-in Go WARP Clean IP Scanner +
// QUIC/MASQUE + UDP Noise engine.
func (d *Daemon) connectWarpDirect(ctx context.Context, e *proxyEngine) (*proxy.Controller, error) {
	if warp.Available() {
		return d.connectWarpOnly(ctx, e)
	}
	n := d.config().Network
	warpStarting.Store(true)
	defer warpStarting.Store(false)

	endpoint := strings.TrimSpace(n.WarpEndpoint)
	if endpoint == "" {
		endpoint = getLastWarpEndpoint()
	}
	noise := warpNoiseFromConfig(n)
	direct, err := warp.ConnectDirect(ctx, warp.DirectConfig{
		DataDir:  warpDir,
		Endpoint: endpoint,
		Noise:    noise,
		Timeout:  connectTimeout,
	})
	if err != nil {
		// If a cached endpoint failed, retry once with a fresh clean-IP scan.
		if endpoint != "" && strings.TrimSpace(n.WarpEndpoint) == "" {
			setLastWarpEndpoint("")
			direct, err = warp.ConnectDirect(ctx, warp.DirectConfig{
				DataDir: warpDir,
				Noise:   noise,
				Timeout: connectTimeout,
			})
		}
		if err != nil {
			return nil, fmt.Errorf("WARP direct connect: %w", err)
		}
	}
	setLastWarpEndpoint(direct.Endpoint())
	warpActive.Store(true)

	server := proxy.Candidate{
		Addr:        direct.Endpoint(),
		CountryCode: "CF",
		CountryName: "WARP Direct",
		CityName:    "MASQUE",
	}
	target, _ := url.Parse("https://warp.invalid:443")
	cfg := e.upstream
	cfg.CustomSession = direct
	cfg.ProxyURL, cfg.Server = target, server
	cfg.Failover, cfg.Location, cfg.Fallback, cfg.Accounts, cfg.Auth = nil, nil, nil, nil, nil
	cfg.Pass = &guardian.ProxyPassInfo{
		RawToken:   "warp-direct",
		Claims:     guardian.ProxyPassClaims{Exp: time.Now().AddDate(10, 0, 0).Unix()},
		ReceivedAt: time.Now(),
	}
	controller, err := proxy.NewController(cfg)
	if err != nil {
		_ = direct.Close()
		return nil, err
	}
	e.connected = true
	e.idle.mu.Lock()
	e.selected, e.selectionSource = server, "warp_direct"
	e.idle.mu.Unlock()
	logx.Info("connected through WARP Direct (MASQUE+Noise) endpoint=%s latency_ms=%d", direct.Endpoint(), direct.LatencyMS())
	return controller, nil
}

// connectWorker establishes a standalone Cloudflare Worker/Pages VLESS+WS
// controller with uTLS and hellosplit ClientHello fragmentation.
func (d *Daemon) connectWorker(_ context.Context, e *proxyEngine) (*proxy.Controller, error) {
	n := d.config().Network
	wCfg := vlessConfigFromWorker(n.Worker)
	if err := wCfg.Validate(); err != nil {
		return nil, fmt.Errorf("worker mode not configured: %w", err)
	}
	session := proxy.NewWorkerSession(wCfg, connectTimeout)

	hostLabel := wCfg.Host
	if hostLabel == "" {
		hostLabel = wCfg.Address
	}
	server := proxy.Candidate{
		Addr:        hostLabel,
		CountryCode: "CF",
		CountryName: "Cloudflare Worker",
		CityName:    "VLESS+WS",
	}
	target, _ := url.Parse("https://worker.invalid:443")
	cfg := e.upstream
	cfg.CustomSession = session
	cfg.ProxyURL, cfg.Server = target, server
	cfg.Failover, cfg.Location, cfg.Fallback, cfg.Accounts, cfg.Auth = nil, nil, nil, nil, nil
	cfg.Pass = &guardian.ProxyPassInfo{
		RawToken:   "worker-vless",
		Claims:     guardian.ProxyPassClaims{Exp: time.Now().AddDate(10, 0, 0).Unix()},
		ReceivedAt: time.Now(),
	}
	controller, err := proxy.NewController(cfg)
	if err != nil {
		return nil, err
	}
	e.connected = true
	e.idle.mu.Lock()
	e.selected, e.selectionSource = server, "worker_vless"
	e.idle.mu.Unlock()
	// Never log Worker UUID.
	logx.Info("connected through Cloudflare Worker (VLESS+WS+Fragment) host=%s address=%s fragment=%s fp=%s",
		wCfg.Host, wCfg.Address, wCfg.Fragment, wCfg.Fingerprint)
	return controller, nil
}

// SetConnectionMode updates network.connection_mode, saves config.json, and
// restarts the proxy engine if the mode changed.
func (d *Daemon) SetConnectionMode(mode string) error {
	mode = strings.ToLower(strings.TrimSpace(mode))
	switch mode {
	case config.ModeAuto, config.ModeFastly, config.ModeDNSTT, config.ModeWarp, config.ModeWorker:
	default:
		return fmt.Errorf("invalid connection mode %q (want auto, fastly, dnstt, warp, or worker)", mode)
	}
	cfg := d.config()
	cfg.Network.ConnectionMode = mode
	if _, err := d.updateSettings(cfg, nil); err != nil {
		return err
	}
	return nil
}

func dnsttConfigFromNetwork(c config.DNSTTConfig) dnstt.Config {
	return dnstt.Config{
		Domain:    c.Domain,
		PubKey:    c.PubKey,
		Transport: c.Transport,
		Resolver:  c.Resolver,
		MTU:       c.MTU,
		Timeout:   connectTimeout,
	}.Normalize()
}

// connectDNSTT establishes an emergency DNS tunnel session (DNSTT over UDP/DoH/DoT).
func (d *Daemon) connectDNSTT(ctx context.Context, e *proxyEngine) (*proxy.Controller, error) {
	n := d.config().Network
	dCfg := dnsttConfigFromNetwork(n.DNSTT)
	if err := dCfg.Validate(); err != nil {
		return nil, fmt.Errorf("dnstt mode not configured: %w", err)
	}
	session, err := dnstt.Connect(ctx, dCfg)
	if err != nil {
		return nil, fmt.Errorf("dnstt connect: %w", err)
	}
	server := proxy.Candidate{
		Addr:        dCfg.Domain,
		CountryCode: "DNS",
		CountryName: "DNS Tunnel (DNSTT)",
		CityName:    strings.ToUpper(dCfg.Transport),
	}
	target, _ := url.Parse("https://dnstt.invalid:443")
	cfg := e.upstream
	cfg.CustomSession = session
	cfg.ProxyURL, cfg.Server = target, server
	cfg.Failover, cfg.Location, cfg.Fallback, cfg.Accounts, cfg.Auth = nil, nil, nil, nil, nil
	cfg.Pass = &guardian.ProxyPassInfo{
		RawToken:   "dnstt-tunnel",
		Claims:     guardian.ProxyPassClaims{Exp: time.Now().AddDate(10, 0, 0).Unix()},
		ReceivedAt: time.Now(),
	}
	controller, err := proxy.NewController(cfg)
	if err != nil {
		_ = session.Close()
		return nil, err
	}
	e.connected = true
	e.idle.mu.Lock()
	e.selected, e.selectionSource = server, "dnstt"
	e.idle.mu.Unlock()
	logx.Info("connected through emergency DNS tunnel (DNSTT) domain=%s transport=%s resolver=%s",
		dCfg.Domain, dCfg.Transport, dCfg.Resolver)
	return controller, nil
}

type dnsttScanResponse struct {
	OK            bool               `json:"ok"`
	BestResolver  string             `json:"best_resolver,omitempty"`
	BestTransport string             `json:"best_transport,omitempty"`
	BestLatencyMS int64              `json:"best_latency_ms,omitempty"`
	Results       []dnstt.ScanResult `json:"results"`
}

func (s *dashboardServer) handleDNSTTScan(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Domain string `json:"domain"`
	}
	if r.Body != nil {
		_ = json.NewDecoder(http.MaxBytesReader(w, r.Body, 32*1024)).Decode(&in)
	}
	domain := strings.TrimSpace(in.Domain)
	if domain == "" {
		domain = strings.TrimSpace(s.d.config().Network.DNSTT.Domain)
	}
	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()
	results := dnstt.ScanResolvers(ctx, domain, nil, 4*time.Second)
	resp := dnsttScanResponse{Results: results}
	if best, ok := dnstt.BestResolver(results); ok {
		resp.OK = true
		resp.BestResolver = best.Resolver
		resp.BestTransport = best.Transport
		resp.BestLatencyMS = best.LatencyMS
	}
	writeJSON(w, http.StatusOK, resp)
}

func (s *dashboardServer) handleDNSTTParse(w http.ResponseWriter, r *http.Request) {
	var in struct {
		URI string `json:"uri"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	parsed, err := dnstt.ParseURI(in.URI)
	if err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, config.DNSTTConfig{
		Domain:    parsed.Domain,
		PubKey:    parsed.PubKey,
		Transport: parsed.Transport,
		Resolver:  parsed.Resolver,
		MTU:       parsed.MTU,
	})
}

func (s *dashboardServer) handleDNSTTTest(w http.ResponseWriter, r *http.Request) {
	dCfg := dnsttConfigFromNetwork(s.d.config().Network.DNSTT)
	if r.Body != nil {
		var override config.DNSTTConfig
		if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32*1024)).Decode(&override); err == nil {
			if override.Configured() {
				dCfg = dnsttConfigFromNetwork(override)
			}
		}
	}
	ctx, cancel := context.WithTimeout(r.Context(), 12*time.Second)
	defer cancel()
	ms, err := dnstt.ProbeServer(ctx, dCfg)
	if err != nil {
		writeJSON(w, http.StatusOK, map[string]any{
			"ok":        false,
			"ms":        ms,
			"resolver":  dCfg.Resolver,
			"transport": dCfg.Transport,
			"error":     err.Error(),
		})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":        true,
		"ms":        ms,
		"resolver":  dCfg.Resolver,
		"transport": dCfg.Transport,
	})
}

func (s *dashboardServer) handleSetMode(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Mode string `json:"mode"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	if err := s.d.SetConnectionMode(in.Mode); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"mode":  s.d.config().Network.EffectiveConnectionMode(),
		"saved": true,
	})
}

type warpScanResponse struct {
	OK            bool              `json:"ok"`
	BestEndpoint  string            `json:"best_endpoint,omitempty"`
	BestLatencyMS int64             `json:"best_latency_ms,omitempty"`
	Results       []warp.ScanResult `json:"results"`
}

func (s *dashboardServer) handleWarpScan(w http.ResponseWriter, r *http.Request) {
	n := s.d.config().Network
	var in struct {
		Sample     int      `json:"sample"`
		Candidates []string `json:"candidates"`
	}
	if r.Body != nil {
		_ = json.NewDecoder(http.MaxBytesReader(w, r.Body, 64*1024)).Decode(&in)
	}
	if in.Sample <= 0 || in.Sample > 24 {
		in.Sample = 10
	}
	ctx, cancel := context.WithTimeout(r.Context(), 12*time.Second)
	defer cancel()
	results := warp.ScanEndpoints(ctx, warp.ScanOptions{
		Pinned:      strings.TrimSpace(n.WarpEndpoint),
		Candidates:  in.Candidates,
		Sample:      in.Sample,
		Concurrency: 6,
		Timeout:     2500 * time.Millisecond,
		Noise:       warpNoiseFromConfig(n),
	})
	resp := warpScanResponse{Results: results}
	if best, ok := warp.BestEndpoint(results); ok {
		resp.OK = true
		resp.BestEndpoint = best.Endpoint
		resp.BestLatencyMS = best.LatencyMS
		setLastWarpEndpoint(best.Endpoint)
	}
	writeJSON(w, http.StatusOK, resp)
}

func (s *dashboardServer) handleWorkerParse(w http.ResponseWriter, r *http.Request) {
	var in struct {
		URI string `json:"uri"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	parsed, err := egress.ParseVLESSURI(in.URI)
	if err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, config.WorkerConfig{
		Address:     parsed.Address,
		Port:        parsed.Port,
		Host:        parsed.Host,
		UUID:        parsed.UUID,
		Path:        parsed.Path,
		Fragment:    parsed.Fragment,
		Fingerprint: parsed.Fingerprint,
	})
}

func (s *dashboardServer) handleWorkerTest(w http.ResponseWriter, r *http.Request) {
	wCfg := vlessConfigFromWorker(s.d.config().Network.Worker)
	if r.Body != nil {
		var override config.WorkerConfig
		if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64*1024)).Decode(&override); err == nil {
			if override.Configured() {
				wCfg = vlessConfigFromWorker(override)
			}
		}
	}
	if err := wCfg.Validate(); err != nil {
		writeJSON(w, http.StatusOK, warpTestResult{Error: err.Error()})
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	res := traceThrough(ctx, func(ctx context.Context, _ string, address string) (net.Conn, error) {
		return egress.DialVLESSWS(ctx, wCfg, address)
	})
	if !res.OK && res.Error == "" {
		res.Error = errors.New("worker connection test failed").Error()
	}
	writeJSON(w, http.StatusOK, res)
}

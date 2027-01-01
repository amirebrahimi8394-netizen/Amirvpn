package service

import (
	"testing"

	"github.com/amirvpn/amirvpn/core/internal/config"
)

func TestNeedsFirefoxAccountByMode(t *testing.T) {
	cfg := config.Default()
	if !needsFirefoxAccount(cfg) {
		t.Fatal("default auto mode without worker should require Firefox account")
	}
	cfg.Network.ConnectionMode = config.ModeWarp
	if needsFirefoxAccount(cfg) {
		t.Fatal("warp mode must not require Firefox account")
	}
	cfg.Network.ConnectionMode = config.ModeWorker
	if needsFirefoxAccount(cfg) {
		t.Fatal("worker mode must not require Firefox account")
	}
	cfg.Network.ConnectionMode = config.ModeDNSTT
	if needsFirefoxAccount(cfg) {
		t.Fatal("dnstt mode must not require Firefox account")
	}
	cfg.Network.ConnectionMode = config.ModeFastly
	if !needsFirefoxAccount(cfg) {
		t.Fatal("fastly mode must require Firefox account")
	}
	cfg.Network.ConnectionMode = config.ModeAuto
	cfg.Network.Worker = config.WorkerConfig{
		Host: "my-worker.workers.dev",
		UUID: "11111111-2222-3333-4444-555555555555",
	}
	if needsFirefoxAccount(cfg) {
		t.Fatal("auto mode with configured worker should not require Firefox account")
	}
}

func TestActiveBackendSelection(t *testing.T) {
	cfg := config.Default()
	if got := activeBackend(cfg, true); got != config.ModeFastly {
		t.Fatalf("auto+accounts = %q, want fastly", got)
	}
	if got := activeBackend(cfg, false); got != config.ModeWarp {
		t.Fatalf("auto+no-accounts = %q, want warp", got)
	}
	cfg.Network.ConnectionMode = config.ModeWorker
	if got := activeBackend(cfg, true); got != config.ModeWorker {
		t.Fatalf("worker mode = %q, want worker", got)
	}
	cfg.Network.ConnectionMode = config.ModeWarp
	if got := activeBackend(cfg, true); got != config.ModeWarp {
		t.Fatalf("warp mode = %q, want warp", got)
	}
}

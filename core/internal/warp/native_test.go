package warp

import (
	"os"
	"path/filepath"
	"testing"
)

func TestLoadOrCreateIdentity(t *testing.T) {
	dir := t.TempDir()
	id1, err := LoadOrCreateIdentity(dir)
	if err != nil {
		t.Fatalf("LoadOrCreateIdentity create: %v", err)
	}
	if id1.PrivateKeyPEM == "" {
		t.Fatal("expected non-empty PrivateKeyPEM")
	}
	path := filepath.Join(dir, nativeIdentityFile)
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("identity file missing: %v", err)
	}
	id2, err := LoadOrCreateIdentity(dir)
	if err != nil {
		t.Fatalf("LoadOrCreateIdentity reload: %v", err)
	}
	if id1.PrivateKeyPEM != id2.PrivateKeyPEM {
		t.Fatal("reloaded identity key differs from created key")
	}
}

func TestDirectAvailable(t *testing.T) {
	if !DirectAvailable() {
		t.Fatal("expected DirectAvailable to be true")
	}
}

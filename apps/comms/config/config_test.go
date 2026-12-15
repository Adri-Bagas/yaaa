package config

import (
	"os"
	"path/filepath"
	"testing"
)

func TestLoadDotEnvRespectsExistingAndEmptyUDP(t *testing.T) {
	dir := t.TempDir()
	envPath := filepath.Join(dir, ".env")
	content := `# HadirKu Comms sample
COMMS_TCP_ADDR=":9100"
COMMS_UDP_ADDR=""
JWT_SECRET='from_dotenv_secret'
`
	if err := os.WriteFile(envPath, []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}

	t.Setenv("COMMS_TCP_ADDR", ":9999")
	_ = os.Unsetenv("COMMS_UDP_ADDR")
	_ = os.Unsetenv("JWT_SECRET")

	if err := loadDotEnv(envPath); err != nil {
		t.Fatalf("loadDotEnv: %v", err)
	}

	if got := envOr("COMMS_TCP_ADDR", ":9000"); got != ":9999" {
		t.Fatalf("expected existing env to win, got %q", got)
	}
	if got := envOrAllowEmpty("COMMS_UDP_ADDR", ":9001"); got != "" {
		t.Fatalf("expected explicit empty COMMS_UDP_ADDR, got %q", got)
	}
	if got := os.Getenv("JWT_SECRET"); got != "from_dotenv_secret" {
		t.Fatalf("expected trimmed quoted JWT_SECRET, got %q", got)
	}
}

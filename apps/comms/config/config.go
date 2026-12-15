package config

import (
	"bufio"
	"os"
	"strings"
)

// Config holds runtime settings for the apps/comms server loaded from ENV.
type Config struct {
	TCPAddr            string
	UDPAddr            string
	InternalAddr       string
	DBPath             string
	UploadDir          string
	JWTSecret          string
	InternalSyncSecret string
	RubyInternalURL    string
}

// Load loads optional .env defaults (without overriding existing OS env vars)
// and reads configuration from environment variables with local defaults.
func Load() Config {
	_ = loadDotEnv(".env")
	return Config{
		TCPAddr:            envOr("COMMS_TCP_ADDR", ":9000"),
		UDPAddr:            envOrAllowEmpty("COMMS_UDP_ADDR", ":9001"),
		InternalAddr:       envOr("COMMS_INTERNAL_ADDR", "127.0.0.1:9002"),
		DBPath:             envOr("COMMS_DB_PATH", "data/comms.db"),
		UploadDir:          envOr("COMMS_UPLOAD_DIR", "storage/uploads"),
		JWTSecret:          strings.TrimSpace(os.Getenv("JWT_SECRET")),
		InternalSyncSecret: envOr("INTERNAL_SYNC_SECRET", "dev-internal-secret"),
		RubyInternalURL:    envOr("RUBY_INTERNAL_URL", "http://127.0.0.1:3000/api/internal/comms/snapshot"),
	}
}

func loadDotEnv(path string) error {
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer func() { _ = f.Close() }()

	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		line = strings.TrimPrefix(line, "export ")
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		key := strings.TrimSpace(k)
		if key == "" {
			continue
		}
		val := strings.TrimSpace(v)
		if len(val) >= 2 && ((val[0] == '"' && val[len(val)-1] == '"') || (val[0] == '\'' && val[len(val)-1] == '\'')) {
			val = val[1 : len(val)-1]
		}
		if _, exists := os.LookupEnv(key); !exists {
			_ = os.Setenv(key, val)
		}
	}
	return sc.Err()
}

func envOr(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

// envOrAllowEmpty distinguishes an unset variable from an explicit empty string
// (e.g. COMMS_UDP_ADDR="" to run in Pure-TCP mode).
func envOrAllowEmpty(key, fallback string) string {
	v, ok := os.LookupEnv(key)
	if !ok {
		return fallback
	}
	return strings.TrimSpace(v)
}

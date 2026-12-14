package config

import (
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

// Load reads configuration from environment variables with local defaults.
func Load() Config {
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

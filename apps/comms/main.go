package main

import (
	"comms/config"
	"comms/hub"
	"comms/server"
	"comms/storage"
	"context"
	"log"
	"os"
	"os/signal"
	"syscall"
)

func main() {
	cfg := config.Load()

	if cfg.JWTSecret == "" {
		log.Println("[warn] JWT_SECRET is unset; running in Phase 1 standalone dev-token mode (dev:<id>:<role>)")
	}

	if err := os.MkdirAll(cfg.UploadDir, 0o755); err != nil {
		log.Fatalf("create upload dir %s: %v", cfg.UploadDir, err)
	}

	db, err := storage.Open(cfg.DBPath)
	if err != nil {
		log.Fatalf("open sqlite %s: %v", cfg.DBPath, err)
	}
	defer func() { _ = db.Close() }()

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	h := hub.New()

	tcpSrv, err := server.StartTCP(ctx, cfg, h)
	if err != nil {
		log.Fatalf("start tcp server: %v", err)
	}
	defer func() { _ = tcpSrv.Shutdown() }()

	var udpSrv *server.UDPServer
	udpStatus := "disabled (Pure-TCP mode)"
	if cfg.UDPAddr != "" {
		udpSrv, err = server.StartUDP(ctx, cfg.UDPAddr, h)
		if err != nil {
			log.Fatalf("start udp server: %v", err)
		}
		defer func() { _ = udpSrv.Close() }()
		udpStatus = udpSrv.Addr().String()
	}

	syncSrv, err := server.StartInternalSync(ctx, cfg.InternalAddr, cfg.InternalSyncSecret, nil)
	if err != nil {
		log.Fatalf("start internal sync server: %v", err)
	}
	defer func() { _ = syncSrv.Close() }()

	log.Printf(
		"HadirKu Comms (Go) ready | TCP=%s | UDP=%s | Internal=%s | DB=%s",
		tcpSrv.Addr().String(),
		udpStatus,
		syncSrv.Addr().String(),
		cfg.DBPath,
	)

	<-ctx.Done()
	log.Println("HadirKu Comms shutting down...")
}

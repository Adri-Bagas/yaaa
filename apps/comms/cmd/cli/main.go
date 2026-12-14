package main

import (
	"bufio"
	"comms/protocol"
	"comms/server"
	"crypto/sha256"
	"encoding/hex"
	"flag"
	"fmt"
	"log"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync/atomic"
	"time"
)

func main() {
	tcpAddr := flag.String("tcp", "127.0.0.1:9000", "HadirKu Comms TCP server address (host:port)")
	udpAddr := flag.String("udp", "127.0.0.1:9001", "HadirKu Comms UDP server address (empty to disable)")
	token := flag.String("token", "dev:41:student", "JWT or Phase-1 dev token (dev:<user_id>:<role>)")
	hexDump := flag.Bool("hex", false, "Print outgoing/incoming raw hex bytes for Wireshark cross-check")
	flag.Parse()

	conn, err := net.DialTimeout("tcp", *tcpAddr, 5*time.Second)
	if err != nil {
		log.Fatalf("TCP connect %s failed: %v", *tcpAddr, err)
	}
	defer func() { _ = conn.Close() }()

	var reqCounter atomic.Uint32

	// Authenticate immediately with AUTH_HELLO
	authID := reqCounter.Add(1)
	authFrame, err := protocol.NewJSONFrame(protocol.OpAuthHello, protocol.FlagNone, authID, server.AuthHelloRequest{
		Token:      *token,
		ClientType: "cli",
	})
	if err != nil {
		log.Fatal(err)
	}
	if err := writeAndLog(conn, authFrame, *hexDump); err != nil {
		log.Fatalf("send AUTH_HELLO failed: %v", err)
	}

	resp, err := readAndLog(conn, *hexDump)
	if err != nil {
		log.Fatalf("read AUTH response failed: %v", err)
	}
	if resp.Opcode != protocol.OpAuthOK {
		log.Fatalf("auth failed (0x%04X): %s", resp.Opcode, string(resp.Payload))
	}

	authOK, err := protocol.DecodeJSON[server.AuthOKResponse](resp)
	if err != nil {
		log.Fatalf("decode AUTH_OK failed: %v", err)
	}
	fmt.Printf("Connected! user_id=%d name=%q roles=%v sid=%s server_time=%s\n", authOK.UserID, authOK.Name, authOK.Roles, authOK.SID, authOK.ServerTime)

	var udpConn net.Conn
	if strings.TrimSpace(*udpAddr) != "" {
		udpConn, err = net.DialTimeout("udp4", *udpAddr, 3*time.Second)
		if err != nil {
			log.Printf("UDP dial %s failed (continuing TCP-only): %v", *udpAddr, err)
			udpConn = nil
		} else {
			defer func() { _ = udpConn.Close() }()
		}
	}

	// Background TCP reader for asynchronous server events/responses
	respCh := make(chan protocol.Frame, 32)
	go func() {
		for {
			f, readErr := readAndLog(conn, *hexDump)
			if readErr != nil {
				close(respCh)
				return
			}
			if f.RequestID == 0 {
				fmt.Printf("\n[EVENT 0x%04X] %s\n> ", f.Opcode, string(f.Payload))
				continue
			}
			respCh <- f
		}
	}()

	fmt.Println("Commands: ping | heartbeat | typing <cid> | channels | history <cid> | send <cid> <msg> | notifs | upload <scope> <scope_id> <path> | logout")
	scanner := bufio.NewScanner(os.Stdin)
	for {
		fmt.Print("> ")
		if !scanner.Scan() {
			break
		}
		line := strings.TrimSpace(scanner.Text())
		if line == "" {
			continue
		}
		parts := strings.Fields(line)
		switch parts[0] {
		case "ping":
			start := time.Now()
			f, _ := protocol.NewJSONFrame(protocol.OpPing, protocol.FlagNone, reqCounter.Add(1), map[string]string{})
			if err := writeAndLog(conn, f, *hexDump); err != nil {
				log.Printf("ping write error: %v", err)
				continue
			}
			reply, ok := <-respCh
			if !ok {
				return
			}
			fmt.Printf("PONG (%v): %s\n", time.Since(start).Round(time.Microsecond), string(reply.Payload))

		case "heartbeat":
			if udpConn == nil {
				fmt.Println("UDP is disabled.")
				continue
			}
			start := time.Now()
			dg, _ := protocol.NewJSONDatagram(protocol.OpUDPHeartbeat, protocol.FlagNone, protocol.UDPHeartbeatPayload{
				SID: authOK.SID,
				TS:  time.Now().Unix(),
			})
			raw, _ := protocol.EncodeDatagram(dg)
			if *hexDump {
				fmt.Printf("[UDP TX %dB]\n%s", len(raw), hex.Dump(raw))
			}
			if _, err := udpConn.Write(raw); err != nil {
				fmt.Printf("UDP write error: %v\n", err)
				continue
			}
			_ = udpConn.SetReadDeadline(time.Now().Add(2 * time.Second))
			buf := make([]byte, protocol.MaxUDPDatagram)
			n, err := udpConn.Read(buf)
			if err != nil {
				fmt.Printf("UDP read timeout/error: %v\n", err)
				continue
			}
			if *hexDump {
				fmt.Printf("[UDP RX %dB]\n%s", n, hex.Dump(buf[:n]))
			}
			ack, err := protocol.DecodeDatagram(buf[:n])
			if err != nil {
				fmt.Printf("UDP decode error: %v\n", err)
				continue
			}
			fmt.Printf("UDP_ACK (%v): %s\n", time.Since(start).Round(time.Microsecond), string(ack.Payload))

		case "typing":
			if udpConn == nil {
				fmt.Println("UDP is disabled.")
				continue
			}
			if len(parts) < 2 {
				fmt.Println("Usage: typing <channel_id>")
				continue
			}
			cid, err := strconv.ParseInt(parts[1], 10, 64)
			if err != nil || cid <= 0 {
				fmt.Println("Invalid channel_id")
				continue
			}
			dg, _ := protocol.NewJSONDatagram(protocol.OpUDPTyping, protocol.FlagNone, protocol.UDPTypingPayload{
				SID:     authOK.SID,
				Scope:   "channel",
				ScopeID: cid,
				Typing:  true,
				TS:      time.Now().Unix(),
			})
			raw, _ := protocol.EncodeDatagram(dg)
			if *hexDump {
				fmt.Printf("[UDP TX %dB]\n%s", len(raw), hex.Dump(raw))
			}
			if _, err := udpConn.Write(raw); err != nil {
				fmt.Printf("UDP write error: %v\n", err)
				continue
			}
			fmt.Println("Sent UDP_TYPING.")

		case "channels":
			sendAndPrint(conn, respCh, &reqCounter, protocol.OpChannelListReq, map[string]any{}, *hexDump)

		case "history":
			if len(parts) < 2 {
				fmt.Println("Usage: history <channel_id>")
				continue
			}
			cid, _ := strconv.ParseInt(parts[1], 10, 64)
			sendAndPrint(conn, respCh, &reqCounter, protocol.OpChannelHistoryReq, map[string]any{"channel_id": cid, "limit": 20}, *hexDump)

		case "send":
			if len(parts) < 3 {
				fmt.Println("Usage: send <channel_id> <message...>")
				continue
			}
			cid, _ := strconv.ParseInt(parts[1], 10, 64)
			body := strings.Join(parts[2:], " ")
			sendAndPrint(conn, respCh, &reqCounter, protocol.OpChannelMsgSend, map[string]any{"channel_id": cid, "body": body}, *hexDump)

		case "notifs":
			sendAndPrint(conn, respCh, &reqCounter, protocol.OpNotifListReq, map[string]any{"limit": 20}, *hexDump)

		case "upload":
			if len(parts) < 4 {
				fmt.Println("Usage: upload <leave_request|lesson_inquiry|channel> <scope_id> <file_path>")
				continue
			}
			scopeKind := parts[1]
			scopeID, _ := strconv.ParseInt(parts[2], 10, 64)
			filePath := parts[3]
			if err := runChunkedUpload(conn, respCh, &reqCounter, scopeKind, scopeID, filePath, *hexDump); err != nil {
				fmt.Printf("Upload error: %v\n", err)
			}

		case "logout", "quit", "exit":
			f, _ := protocol.NewJSONFrame(protocol.OpLogout, protocol.FlagNone, reqCounter.Add(1), map[string]bool{})
			_ = writeAndLog(conn, f, *hexDump)
			_, _ = <-respCh
			fmt.Println("Logged out.")
			return

		default:
			fmt.Println("Unknown command.")
		}
	}
}

func sendAndPrint(conn net.Conn, respCh <-chan protocol.Frame, reqCounter *atomic.Uint32, op uint16, payload any, dump bool) {
	f, err := protocol.NewJSONFrame(op, protocol.FlagNone, reqCounter.Add(1), payload)
	if err != nil {
		fmt.Printf("encode error: %v\n", err)
		return
	}
	if err := writeAndLog(conn, f, dump); err != nil {
		fmt.Printf("write error: %v\n", err)
		return
	}
	reply, ok := <-respCh
	if !ok {
		return
	}
	fmt.Printf("[RESP 0x%04X] %s\n", reply.Opcode, string(reply.Payload))
}

func runChunkedUpload(conn net.Conn, respCh <-chan protocol.Frame, reqCounter *atomic.Uint32, scopeKind string, scopeID int64, filePath string, dump bool) error {
	data, err := os.ReadFile(filePath)
	if err != nil {
		return err
	}
	sum := sha256.Sum256(data)
	sumHex := hex.EncodeToString(sum[:])

	mime := "image/png"
	switch strings.ToLower(filepath.Ext(filePath)) {
	case ".jpg", ".jpeg":
		mime = "image/jpeg"
	case ".pdf":
		mime = "application/pdf"
	}

	initFrame, _ := protocol.NewJSONFrame(protocol.OpFileUploadInit, protocol.FlagNone, reqCounter.Add(1), map[string]any{
		"scope_kind": scopeKind,
		"scope_id":   scopeID,
		"filename":   filepath.Base(filePath),
		"mime_type":  mime,
		"byte_size":  len(data),
		"sha256":     sumHex,
	})
	if err := writeAndLog(conn, initFrame, dump); err != nil {
		return err
	}
	initResp := <-respCh
	if initResp.Opcode == protocol.OpError {
		return fmt.Errorf("%s", string(initResp.Payload))
	}
	initData, err := protocol.DecodeJSON[struct {
		UploadID  string `json:"upload_id"`
		ChunkSize int    `json:"chunk_size"`
	}](initResp)
	if err != nil {
		return err
	}

	uidBytes, _ := hex.DecodeString(initData.UploadID)
	var uid [16]byte
	copy(uid[:], uidBytes)

	chunkSize := initData.ChunkSize
	if chunkSize <= 0 || chunkSize > protocol.MaxChunkData {
		chunkSize = protocol.MaxChunkData
	}

	var idx uint32
	for off := 0; off < len(data); off += chunkSize {
		end := off + chunkSize
		if end > len(data) {
			end = len(data)
		}
		payload, err := protocol.EncodeChunk(protocol.ChunkPayload{
			UploadID:   uid,
			ChunkIndex: idx,
			Data:       data[off:end],
		})
		if err != nil {
			return err
		}
		chunkFrame := protocol.Frame{
			Version:   protocol.ProtocolVersion,
			Opcode:    protocol.OpFileUploadChunk,
			Flags:     protocol.FlagBinary,
			RequestID: reqCounter.Add(1),
			Payload:   payload,
		}
		if err := writeAndLog(conn, chunkFrame, dump); err != nil {
			return err
		}
		ack := <-respCh
		if ack.Opcode == protocol.OpError {
			return fmt.Errorf("%s", string(ack.Payload))
		}
		idx++
	}

	doneFrame, _ := protocol.NewJSONFrame(protocol.OpFileUploadDone, protocol.FlagNone, reqCounter.Add(1), map[string]string{
		"upload_id": initData.UploadID,
	})
	if err := writeAndLog(conn, doneFrame, dump); err != nil {
		return err
	}
	doneResp := <-respCh
	fmt.Printf("[UPLOAD DONE 0x%04X] %s\n", doneResp.Opcode, string(doneResp.Payload))
	return nil
}

func writeAndLog(conn net.Conn, f protocol.Frame, dump bool) error {
	raw, err := protocol.EncodeFrame(f)
	if err != nil {
		return err
	}
	if dump {
		fmt.Printf("[TCP TX 0x%04X %dB]\n%s", f.Opcode, len(raw), hex.Dump(raw))
	}
	_, err = conn.Write(raw)
	return err
}

func readAndLog(conn net.Conn, dump bool) (protocol.Frame, error) {
	f, err := protocol.ReadFrame(conn)
	if err != nil {
		return protocol.Frame{}, err
	}
	if dump {
		if raw, encErr := protocol.EncodeFrame(f); encErr == nil {
			fmt.Printf("[TCP RX 0x%04X %dB]\n%s", f.Opcode, len(raw), hex.Dump(raw))
		}
	}
	return f, nil
}

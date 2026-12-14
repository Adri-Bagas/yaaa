package main

import (
	"bufio"
	"comms/protocol"
	"comms/server"
	"encoding/hex"
	"flag"
	"fmt"
	"log"
	"net"
	"os"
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
	fmt.Printf("Connected! user_id=%d roles=%v sid=%s server_time=%s\n", authOK.UserID, authOK.Roles, authOK.SID, authOK.ServerTime)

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
	respCh := make(chan protocol.Frame, 16)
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

	fmt.Println("Commands: ping | heartbeat | typing <channel_id> | logout")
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

		case "logout", "quit", "exit":
			f, _ := protocol.NewJSONFrame(protocol.OpLogout, protocol.FlagNone, reqCounter.Add(1), map[string]bool{})
			_ = writeAndLog(conn, f, *hexDump)
			_, _ = <-respCh
			fmt.Println("Logged out.")
			return

		default:
			fmt.Println("Unknown command. Try: ping | heartbeat | typing <channel_id> | logout")
		}
	}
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

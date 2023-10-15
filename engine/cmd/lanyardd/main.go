// lanyardd runs the Lanyard engine on a Linux or macOS machine. It is what the
// end-to-end test uses, and it is handy for trying the engine without Xcode:
//
//	go run ./cmd/lanyardd -config config.json
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"log"
	"os"
	"os/signal"
	"syscall"
	"time"

	"lanyard"
)

func main() {
	cfgPath := flag.String("config", "", "path to the JSON config")
	statsEvery := flag.Duration("stats", 5*time.Second, "how often to print stats JSON to stdout (0 to disable)")
	flag.Parse()
	if *cfgPath == "" {
		log.Fatal("-config is required")
	}
	data, err := os.ReadFile(*cfgPath)
	if err != nil {
		log.Fatal(err)
	}
	var cfg lanyard.Config
	if err := json.Unmarshal(data, &cfg); err != nil {
		log.Fatalf("config: %v", err)
	}
	srv, err := lanyard.Start(cfg)
	if err != nil {
		log.Fatalf("start: %v", err)
	}
	fmt.Fprintln(os.Stderr, "ready")

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, os.Interrupt, syscall.SIGTERM)
	var tick <-chan time.Time
	if *statsEvery > 0 {
		t := time.NewTicker(*statsEvery)
		defer t.Stop()
		tick = t.C
	}
	for {
		select {
		case <-sig:
			_ = srv.Close()
			return
		case <-tick:
			b, _ := json.Marshal(srv.Stats())
			fmt.Println(string(b))
		}
	}
}

// The C API the iOS app calls. One server at a time. Strings returned by these
// functions are malloc'd and must be freed with LanyardFree.
package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"encoding/json"
	"fmt"
	"sync"
	"unsafe"

	"lanyard"
)

var (
	mu  sync.Mutex
	srv *lanyard.Server
)

func errString(s string) *C.char { return C.CString(s) }

// LanyardStart starts the WireGuard server and proxy from a JSON Config.
// It returns nil on success, or an error message.
//
//export LanyardStart
func LanyardStart(configJSON *C.char) (result *C.char) {
	defer func() {
		if r := recover(); r != nil {
			result = errString(fmt.Sprint("panic: ", r))
		}
	}()
	if configJSON == nil {
		return errString("no config")
	}
	mu.Lock()
	defer mu.Unlock()
	if srv != nil {
		_ = srv.Close()
		srv = nil
	}
	var cfg lanyard.Config
	if err := json.Unmarshal([]byte(C.GoString(configJSON)), &cfg); err != nil {
		return errString("config: " + err.Error())
	}
	s, err := lanyard.Start(cfg)
	if err != nil {
		return errString(err.Error())
	}
	srv = s
	return nil
}

// LanyardStop stops the server and waits for its connections to close.
//
//export LanyardStop
func LanyardStop() {
	mu.Lock()
	defer mu.Unlock()
	if srv == nil {
		return
	}
	defer func() { _ = recover() }()
	_ = srv.Close()
	srv = nil
}

// LanyardSetPeers replaces the allowed devices. configJSON is {"peers": [...]}.
// It returns nil on success, or an error message.
//
//export LanyardSetPeers
func LanyardSetPeers(configJSON *C.char) (result *C.char) {
	defer func() {
		if r := recover(); r != nil {
			result = errString(fmt.Sprint("panic: ", r))
		}
	}()
	if configJSON == nil {
		return errString("no peers")
	}
	mu.Lock()
	defer mu.Unlock()
	if srv == nil {
		return errString("not running")
	}
	var body struct {
		Peers []lanyard.Peer `json:"peers"`
	}
	if err := json.Unmarshal([]byte(C.GoString(configJSON)), &body); err != nil {
		return errString("peers: " + err.Error())
	}
	if err := srv.SetPeers(body.Peers); err != nil {
		return errString(err.Error())
	}
	return nil
}

// LanyardStats returns a JSON object with byte totals and per-peer stats, or
// nil when the server isn't running.
//
//export LanyardStats
func LanyardStats() (result *C.char) {
	defer func() {
		if recover() != nil {
			result = nil
		}
	}()
	mu.Lock()
	s := srv
	mu.Unlock()
	if s == nil {
		return nil
	}
	b, err := json.Marshal(s.Stats())
	if err != nil {
		return nil
	}
	return C.CString(string(b))
}

// LanyardFree frees a string returned by this library.
//
//export LanyardFree
func LanyardFree(p *C.char) {
	if p != nil {
		C.free(unsafe.Pointer(p))
	}
}

// LanyardVersion returns the engine version. Free it with LanyardFree.
//
//export LanyardVersion
func LanyardVersion() *C.char { return C.CString(lanyard.Version) }

func main() {}

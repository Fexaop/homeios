# Lanyard

A minimal, macOS-themed iPhone app that shares the iPhone's own internet
connection with devices on its Personal Hotspot, in a way that looks like the
phone's own traffic.

Devices join your Personal Hotspot, send their traffic through a WireGuard
tunnel (or an HTTP/SOCKS5 proxy) to Lanyard, and Lanyard **ends those
connections inside the app and opens new ones with the iPhone's own sockets**.
To the carrier, the connections come from the iPhone itself: no VPN profile, no
VPN entitlement, no jailbreak, no root, no account, no analytics, no cloud.

> **Why?** Carriers can tell when traffic comes from a hotspot client (TTL,
> extra NAT hop, OS fingerprints, and so on). Lanyard re-originates every TCP
> connection and UDP flow from the phone, so shared traffic leaves from the
> iPhone like the phone's own traffic.
>
> **Be aware:** this does not hide anything from inspection or encryption, and
> using it may conflict with your carrier's tethering terms. Tethering may be
> limited, throttled or billed. Use at your own risk.

## How it works

```
 device ──WireGuard UDP──▶ wireguard-go ──▶ stackTun ──▶ gVisor netstack ──▶ Go net.Dialer ──▶ internet
 device ──HTTP/SOCKS5────▶ proxy (same port, sniffed) ─────────────────────▶ Go net.Dialer ──▶ internet
```

* **WireGuard server**: [wireguard-go](https://git.zx2c4.com/wireguard-go) handles
  handshakes and encryption. `engine/bind.go` binds its UDP socket only to the
  hotspot bridge address (`172.20.10.x`), never to cellular or Wi-Fi.
* **Userspace TCP/IP stack**: [gVisor's netstack](https://gvisor.dev) terminates
  the devices' TCP connections and UDP flows (SACK, CUBIC, 4 MB max windows,
  large socket buffers, 64 KB relay buffers). No kernel tun device is needed.
* **Re-originating dialer**: each accepted TCP connection and UDP flow is dialed
  again with Go's `net.Dialer` from the iPhone, with 1 MB socket buffers and
  `TCP_NODELAY`.
* **Proxy**: on the same hotspot address, port 8118 by default, an HTTP proxy
  (`CONNECT` and plain HTTP) and a SOCKS5 proxy (no-auth `CONNECT` and IPv4 UDP
  `ASSOCIATE`) share one port; the first byte (`0x05` = SOCKS5) picks the
  protocol. Only clients from `172.20.10.0/28` are accepted.
* **Keep-alive**: while sharing, the app loops a silent audio clip with
  `AVAudioSession` (`.playback` + `.mixWithOthers`) so iOS keeps it running in
  the background. Music keeps playing.
* **Local Network access**: iOS 17+ blocks replies to local-network peers until
  the user grants Local Network access. Lanyard triggers the prompt with a
  Bonjour browse for `_lanyard._tcp` and warns if access was denied.
* **UI**: one SwiftUI screen styled as a small macOS desktop: dark gradient
  wallpaper, menu bar, a single window with traffic lights, sidebar and a mini
  dock. Three tabs: Share, Devices, Settings.

The engine architecture follows [Tether](https://github.com/viktor-svirsky/tether)
(MIT) by Viktor Svirskyi; see `NOTICE`.

## Repository layout

```
engine/                 Go engine (module "lanyard")
  server.go             WireGuard + gVisor stack, TCP/UDP forwarders, stats
  proxy.go              HTTP CONNECT, plain HTTP, SOCKS5, SOCKS5 UDP ASSOCIATE
  bind.go               hotspot-only UDP bind for wireguard-go
  tun.go                wireguard-go tun.Device bridged to the gVisor stack
  config.go             JSON config parsing and defaults
  lanyard_test.go       unit and integration tests
  memlimit_ios.go       soft memory limit for iOS builds
  capi/exports.go       C API called from Swift (LanyardStart, LanyardStop, ...)
  cmd/lanyardd/         Linux command-line driver
ios/                    SwiftUI iPhone app (XcodeGen project)
  project.yml           project spec; preGenCommand builds the engine
  Lanyard/              Swift sources + assets
scripts/
  build-engine.sh       builds engine/build/LanyardWG.xcframework (macOS + Xcode)
  e2e-linux.sh          full tunnel/proxy end-to-end test in Linux namespaces
```

## Building on macOS

Requirements:

* macOS with Xcode 15 or newer (iOS 17 SDK) and command line tools
* Go 1.27.3 or newer (`brew install go`; Go's automatic toolchain switch
  downloads the version pinned in `engine/go.mod` if yours is older)
* [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

Steps:

```sh
# 1. Put your Apple ID team ID (Xcode > Settings > Accounts) in ios/project.yml:
#      DEVELOPMENT_TEAM: "ABCDE12345"
#    or pick a team in Xcode after generating.

# 2. Generate the project. This first runs scripts/build-engine.sh, which builds
#    engine/capi for the iPhone and simulator into engine/build/LanyardWG.xcframework.
cd ios
xcodegen generate

# 3. Open ios/Lanyard.xcodeproj, select your iPhone (iOS 17+), and Run.
open Lanyard.xcodeproj
```

Notes:

* No paid developer account or VPN entitlement is needed. A free Apple ID
  personal team works; apps signed with it expire after 7 days. Tools such as
  SideStore or AltStore can refresh/re-sign builds.
* `scripts/build-engine.sh` needs `go`, `xcrun`, `lipo` and `xcodebuild` and
  must run on macOS. It skips rebuilding when the Go sources and toolchain are
  unchanged.
* The app icon is `ios/Lanyard/Assets.xcassets/AppIcon.appiconset/icon-1024.png`.

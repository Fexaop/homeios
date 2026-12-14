# Lanyard

A minimal, native SwiftUI iPhone app with Liquid Glass surfaces that shares the
iPhone's own internet connection with devices on its Personal Hotspot, in a way
that looks like the phone's own traffic.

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
* **Live Activity**: while sharing, Lanyard keeps a Live Activity up to date
  with current download/upload speeds, session totals, connected devices and
  elapsed time on the Lock Screen and in the Dynamic Island. The compact island
  shows both download and upload speeds. It updates every couple of seconds
  while the engine is running, including in the background, and restarts itself
  when the app returns to the foreground if iOS ended it.
* **Local Network access**: iOS 17+ blocks replies to local-network peers until
  the user grants Local Network access. Lanyard triggers the prompt with a
  Bonjour browse for `_lanyard._tcp` and warns if access was denied.
* **UI**: native SwiftUI tab navigation (Share, Devices, Settings) with a
  navigation stack per tab. On iOS 26, cards, buttons, the power orb and the
  system bars use native Liquid Glass (`glassEffect`, `GlassEffectContainer`,
  glass button styles); iOS 17–25 fall back to translucent materials. The app
  follows the system light/dark appearance.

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
  Lanyard/              app Swift sources + assets
  Shared/               ActivityAttributes shared by the app and widget
  LanyardWidgets/       Live Activity / Dynamic Island widget extension
scripts/
  build-engine.sh       builds engine/build/LanyardWG.xcframework (macOS + Xcode)
  e2e-linux.sh          full tunnel/proxy end-to-end test in Linux namespaces
```

## Building on macOS

Requirements:

* macOS with Xcode 15 or newer (iOS 17 SDK) and command line tools. Build with
  Xcode 26 for the native iOS 26 Liquid Glass APIs; older Xcode versions still
  compile with the translucent-material fallback.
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
* The Live Activity widget extension (`LanyardWidgets`) uses its own App ID
  (`dev.lanyard.app.widgets`), so a free Apple ID spends one extra App ID on it;
  signing tools need to sign both the app and its embedded extension.
* `scripts/build-engine.sh` needs `go`, `xcrun`, `lipo` and `xcodebuild` and
  must run on macOS. It skips rebuilding when the Go sources and toolchain are
  unchanged.
* The app icon is `ios/Lanyard/Assets.xcassets/AppIcon.appiconset/icon-1024.png`.

## Using Lanyard

1. Turn on **Personal Hotspot** (Settings → Personal Hotspot → Allow Others to
   Join) and have the device join your iPhone's hotspot Wi-Fi.
2. Open Lanyard. When iOS asks for **Local Network** access, allow it. (Without
   it, devices can reach Lanyard but its replies are blocked.) If you denied it,
   the Share tab shows a warning; enable it in Settings → Lanyard → Local
   Network.
3. Tap the big power button. It turns green and the Share screen shows the
   active hotspot, connected devices, live speeds and a traffic graph. A Live
   Activity appears on the Lock Screen and in the Dynamic Island with live
   download/upload speeds.
4. Go to **Devices → Add Device**, name the device, and scan the QR code with
   the official WireGuard app (App Store / Play Store → `+` → Create from QR
   code). Then turn the tunnel on. Tap a device to open its setup card, where
   **Rename** changes its label without changing its keys or config.
5. Long-press a device row to copy its WireGuard config or Lanyard's proxy
   address.
6. Prefer no WireGuard? Point a device's HTTP or SOCKS5 proxy at
   `172.20.10.1:8118` (changeable in Settings). SOCKS5 carries UDP too.

While sharing, iOS shows an audio indicator in the status bar / Control Center;
that is the silent keep-alive clip. The tunnel is meant to stay in the
background, and the Live Activity keeps showing the latest speeds there. If iOS
suspends the app anyway (low power mode, phone call audio interruption that
does not resume), reopen Lanyard. Live Activities can be disabled per app in
iOS Settings → Lanyard → Live Activities; if disabled, sharing still works but
the Live Activity is not shown, and the Share tab shows a warning when you
start sharing.

### Installing on iPhone without a Mac

Every `v*` tag builds a Release on GitHub with an unsigned
`Lanyard-<tag>-unsigned.ipa` attached. You sign and install it with your own
Apple ID:

1. On your iPhone install **LocalDevVPN** from the App Store, and on a Linux or
   Windows computer do the one-time **SideStore** setup with **iloader**
   (<https://docs.sidestore.io>): connect the iPhone, sign in with your Apple ID,
   and install SideStore.
2. On the iPhone trust your Apple ID under Settings → General → VPN & Device
   Management, enable Settings → Privacy & Security → Developer Mode, and
   connect LocalDevVPN. Sign in to SideStore with the same Apple ID.
3. Download the unsigned IPA from the GitHub Release page on the iPhone. In
   SideStore open **My Apps** → **+** and choose the IPA; SideStore signs it and
   installs Lanyard.
4. Free Apple IDs expire after 7 days; keep LocalDevVPN connected and tap
   **Refresh All** in SideStore before it expires (SideStore counts as one of
   the three free sideloaded apps). The Live Activity widget extension is part
   of the same IPA and uses an additional free App ID (out of 10 per week).

On Windows or macOS you can instead drag the unsigned IPA into **Sideloadly**
with the iPhone connected by USB, enter your Apple ID, and press Start.

Network plan:

| Item | Value |
| --- | --- |
| Server tunnel address | `10.66.66.1/24` |
| Device addresses | `10.66.66.2` … `10.66.66.254`, `/32` each |
| Client `AllowedIPs` | `0.0.0.0/0` |
| Client `DNS` | `1.1.1.1` (configurable) |
| MTU | `1420` |
| PersistentKeepalive | `25` |
| WireGuard listen | hotspot bridge address (usually `172.20.10.1`), UDP 51820 |
| Proxy listen | same hotspot address, TCP 8118 (HTTP + SOCKS5) |

## Limits and caveats

* **IPv4 only.** Client configs route `0.0.0.0/0`; IPv6 is neither routed nor
  advertised, and the SOCKS5 UDP relay is IPv4-only.
* **No ICMP** (ping through the tunnel gets no reply). TCP and UDP work.
* **Plain HTTP proxy carries TCP only**; use SOCKS5 (or SOCKS5 UDP ASSOCIATE)
  for UDP. HTTPS through an HTTP proxy uses `CONNECT`.
* **The proxy has no authentication.** It only accepts clients from the
  hotspot subnet (`172.20.10.0/28`, overridable in the engine config with
  `allowAnyClient`, but the app never sets that), and only listens on the
  hotspot bridge address.
* **Ports 51820 and 8118 must be free** on the hotspot address. If starting
  fails, change them in Settings while sharing is off. Existing device configs
  keep the old port/hotspot address; remove and re-add the device (or edit its
  config) after changing them.
* **The hotspot must stay on.** Lanyard checks every few seconds and stops
  with a message if Personal Hotspot turns off or its address changes.
* **Live Activity limits.** iOS caps how long a Live Activity stays active and
  may thin out updates in Low Power Mode or when Live Activities are disabled
  for Lanyard. The Live Activity is a status display only; it does not keep the
  app alive by itself (the background audio keep-alive does).
* **Device keys live in `UserDefaults`** on the iPhone (the server key and each
  device's private key, so QR codes can be shown again). Anyone with access to
  an unlocked, backed-up device could read them. Uninstalling the app erases
  all keys and devices; existing device configs then need to be re-added.
* **Carrier terms and detection.** Lanyard makes traffic originate from the
  iPhone's own sockets, which defeats hotspot-client signatures, but carriers
  can still inspect traffic, throttle, or enforce tethering terms. There is no
  guarantee of anonymity or of "unlimited" tethering.
* The engine follows the iPhone's routing/DNS for its outbound sockets.
  Changing DNS in Settings only changes what tunnel clients are told to use
  (`DNS = ...` in their config).
* iOS-specific battery/background behavior: the silent audio trick is accepted
  for apps you install yourself, not for App Store review.

## Testing

Engine tests (Linux or macOS, Go 1.27+):

```sh
cd engine
gofmt -l .
go vet ./...
go test -race -count=1 ./...
```

End-to-end test in isolated Linux network namespaces (needs `unshare`, `wg`,
`python3`; no root required):

```sh
./scripts/e2e-linux.sh
```

It starts `lanyardd` on one side, connects a real kernel WireGuard client as a
hotspot client, and verifies: tunnel TCP and UDP, SOCKS5 CONNECT to IP and to a
domain (remote DNS), HTTP proxy, HTTP CONNECT, SOCKS5 UDP ASSOCIATE, refusal of
non-hotspot proxy clients, WireGuard handshake stats and byte counters.

The SwiftUI app and `scripts/build-engine.sh` require macOS with Xcode and could
not be compiled in the Linux environment where the engine was developed.

## Privacy

* No accounts, no telemetry, no analytics, no cloud, no third-party SDKs.
* Settings, devices and keys are stored locally in `UserDefaults`.
* The only network connections are the ones Lanyard makes on behalf of
  connected devices (or proxy clients).

## License

MIT, see `LICENSE`. Third-party credits are in `NOTICE`:
Tether (MIT), wireguard-go (MIT), gVisor (Apache-2.0).

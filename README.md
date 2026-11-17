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

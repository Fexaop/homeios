#!/usr/bin/env bash
# End-to-end test of the Lanyard engine on Linux, without root and without
# touching the host's network: everything runs in a user + network namespace.
#
#   topology
#   origin (10.99.0.1, dummy0)  <--  lanyardd  <-- veth 10.200.0.1
#                                                     |
#                                        client netns: veth 10.200.0.2
#                                          wg0 10.66.66.2, endpoint 10.200.0.1:51820
#
# It checks: WireGuard handshake, TCP through the tunnel, UDP through the
# tunnel, SOCKS5 CONNECT, HTTP proxy, HTTP CONNECT and SOCKS5 UDP ASSOCIATE.
set -euo pipefail

if [ "${LANYARD_E2E_NS:-}" != "1" ]; then
    command -v unshare >/dev/null || { echo "unshare is needed" >&2; exit 1; }
    command -v wg >/dev/null || { echo "wireguard-tools (wg) is needed" >&2; exit 1; }
    command -v python3 >/dev/null || { echo "python3 is needed" >&2; exit 1; }
    if [ "$(id -u)" = 0 ]; then
        # Root already has CAP_SYS_ADMIN; a user namespace would drop its
        # access to runner-owned files on hosts where /home is not world-readable.
        LANYARD_E2E_NS=1 exec unshare -n bash "$0" "$@"
    fi
    LANYARD_E2E_NS=1 exec unshare -Urn bash "$0" "$@"
fi

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d /tmp/lanyard-e2e.XXXXXX)
CLIENT_PID=""
LANYARD_PID=""
HTTP_PID=""
DNS_PID=""
UDP_PID=""

cleanup() {
    set +e
    for p in "$LANYARD_PID" "$HTTP_PID" "$DNS_PID" "$UDP_PID" ${CLIENT_PID:+"$CLIENT_PID"}; do
        kill "$p" 2>/dev/null
    done
    wait 2>/dev/null
    rm -rf "$WORK"
}
trap cleanup EXIT

echo "==> building lanyardd"
(cd "$ROOT/engine" && go build -o "$WORK/lanyardd" ./cmd/lanyardd)

WWW="$WORK/www"
mkdir -p "$WWW"
echo "hello from lanyard" > "$WWW/hello.txt"

wg genkey > "$WORK/server.key" 2>/dev/null
wg pubkey < "$WORK/server.key" > "$WORK/server.pub"
wg genkey > "$WORK/client.key" 2>/dev/null
wg pubkey < "$WORK/client.key" > "$WORK/client.pub"

python3 - "$WORK" <<'PY'
import base64, json, pathlib, sys
d = pathlib.Path(sys.argv[1])
def hexkey(name):
    return base64.b64decode((d / name).read_text().strip()).hex()
cfg = {
    "privateKey": hexkey("server.key"),
    "addresses": ["10.66.66.1/24", "fd66:66:66::1/64"],
    "hosts": ["10.200.0.1"],
    "listenPort": 51820,
    "proxyPort": 8118,
    "allowAnyClient": True,
    "peers": [{
        "publicKey": hexkey("client.pub"),
        "allowedIPs": ["10.66.66.2/32"],
        "name": "e2e-laptop",
    }],
}
(d / "config.json").write_text(json.dumps(cfg))
PY

cat > "$WORK/udpecho.py" <<'PY'
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(("10.99.0.1", 9999))
while True:
    data, addr = s.recvfrom(65535)
    s.sendto(b"echo:" + data, addr)
PY

cat > "$WORK/udpclient.py" <<'PY'
import socket, struct
dst_ip, dst_port = "10.99.0.1", 9999

# UDP straight through the WireGuard tunnel.
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.settimeout(5)
s.sendto(b"ping-tunnel", (dst_ip, dst_port))
data, _ = s.recvfrom(65535)
assert data == b"echo:ping-tunnel", data
print("   tunnel udp: ok")

# UDP through a SOCKS5 UDP ASSOCIATE.
t = socket.create_connection(("10.200.0.1", 8118), timeout=5)
t.sendall(b"\x05\x01\x00")
assert t.recv(2) == b"\x05\x00"
t.sendall(b"\x05\x03\x00\x01\x00\x00\x00\x00\x00\x00")
rep = t.recv(10)
assert rep[:4] == b"\x05\x00\x00\x01", rep
bnd_ip = socket.inet_ntoa(rep[4:8])
bnd_port = struct.unpack("!H", rep[8:10])[0]
u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
u.settimeout(5)
hdr = b"\x00\x00\x00\x01" + socket.inet_aton(dst_ip) + struct.pack("!H", dst_port)
u.sendto(hdr + b"ping-socks", (bnd_ip, bnd_port))
pkt, _ = u.recvfrom(65535)
assert pkt[:4] == b"\x00\x00\x00\x01", pkt
rport = struct.unpack("!H", pkt[8:10])[0]
assert socket.inet_ntoa(pkt[4:8]) == dst_ip and rport == dst_port, pkt
assert pkt[10:] == b"echo:ping-socks", pkt
print("   socks5 udp: ok")
t.close()
PY

echo "==> setting up namespaces"
ip link set lo up
ip link add dummy0 type dummy
ip addr add 10.99.0.1/24 dev dummy0
ip link set dummy0 up

unshare -n sleep 300 &
CLIENT_PID=$!
for _ in $(seq 1 50); do [ -e "/proc/$CLIENT_PID/ns/net" ] && break; sleep 0.05; done

ip link add veth0 type veth peer name veth1
ip link set veth1 netns "$CLIENT_PID"
ip addr add 10.200.0.1/24 dev veth0
ip link set veth0 up

client() { nsenter -t "$CLIENT_PID" -n "$@"; }
client ip link set lo up
client ip addr add 10.200.0.2/24 dev veth1
client ip link set veth1 up
client ip route add default via 10.200.0.1

python3 -m http.server 8080 --bind 10.99.0.1 --directory "$WWW" >"$WORK/http.log" 2>&1 &
HTTP_PID=$!
python3 -m http.server 8081 --bind 127.0.0.1 --directory "$WWW" >"$WORK/dns.log" 2>&1 &
DNS_PID=$!
python3 "$WORK/udpecho.py" >"$WORK/udp.log" 2>&1 &
UDP_PID=$!

"$WORK/lanyardd" -config "$WORK/config.json" -stats 1s >"$WORK/stats.log" 2>"$WORK/lanyardd.log" &
LANYARD_PID=$!
sleep 1
grep -q ready "$WORK/lanyardd.log" || { echo "lanyardd failed:"; cat "$WORK/lanyardd.log"; exit 1; }

echo "==> bringing up the WireGuard client"
VPN_IP=$(client ip -4 addr show veth1 | awk '/inet /{print $2}' | cut -d/ -f1)
client ip link add wg0 type wireguard
client ip addr add 10.66.66.2/24 dev wg0
# Recent Ubuntu AppArmor profiles confine wg to /etc/wireguard for key files,
# so pass the private key over stdin instead of by path.
cat "$WORK/client.key" | client wg set wg0 private-key /dev/stdin \
    peer "$(cat "$WORK/server.pub")" \
    endpoint 10.200.0.1:51820 \
    allowed-ips 0.0.0.0/0 \
    persistent-keepalive 25
client ip link set wg0 up
client ip route add 10.99.0.0/24 dev wg0
sleep 1

check() { # name, expected, command...
    local name=$1 expected=$2; shift 2
    local got
    got=$("$@" 2>&1) || { echo "FAIL $name: $got"; exit 1; }
    if [ "$got" != "$expected" ]; then
        echo "FAIL $name: got [$got], want [$expected]"; exit 1
    fi
    echo "   $name: ok"
}

echo "==> tests"
check "wg tunnel tcp" "hello from lanyard" client curl -sS --max-time 8 http://10.99.0.1:8080/hello.txt
check "socks5 connect" "hello from lanyard" client curl -sS --max-time 8 --socks5-hostname 10.200.0.1:8118 http://10.99.0.1:8080/hello.txt
check "socks5 remote dns" "hello from lanyard" client curl -sS --max-time 8 --noproxy "" --socks5-hostname 10.200.0.1:8118 http://localhost:8081/hello.txt
check "http proxy" "hello from lanyard" client curl -sS --max-time 8 -x http://10.200.0.1:8118 http://10.99.0.1:8080/hello.txt
check "http connect" "hello from lanyard" client curl -sS --max-time 8 -x http://10.200.0.1:8118 --proxytunnel http://10.99.0.1:8080/hello.txt
client python3 "$WORK/udpclient.py" | sed 's/^/   /'

sleep 1.2
echo "==> wireguard state"
client wg show wg0 | sed 's/^/   /'
client wg show wg0 latest-handshakes | awk '{exit ($2 > 0) ? 0 : 1}' || { echo "FAIL: no handshake"; exit 1; }

echo "==> engine stats"
python3 - "$WORK/stats.log" <<'PY'
import json, sys
lines = [l for l in open(sys.argv[1]).read().splitlines() if l.startswith("{")]
assert lines, "no stats printed"
st = json.loads(lines[-1])
assert st["up"] > 0 and st["down"] > 0, st
assert st["proxy"] is True, st
assert st["peers"] and st["peers"][0]["handshake"] > 0, st
assert st["peers"][0]["name"] == "e2e-laptop", st
print(f"   up={st['up']} down={st['down']} peer={st['peers'][0]['handshake']} name={st['peers'][0]['name']}: ok")
PY

echo "ALL E2E TESTS PASSED"

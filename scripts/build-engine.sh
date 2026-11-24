#!/usr/bin/env bash
# Builds engine/ (Go) into engine/build/LanyardWG.xcframework for the iPhone.
# xcodegen runs it before generating the Xcode project
# (preGenCommand in ios/project.yml), and it skips the build when the Go
# sources, Go version and this script haven't changed since the last build.
# Adapted from Tether's scripts/build-wireguard.sh (MIT).
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
src=$root/engine
out=$src/build
stamp=$out/sources.sha

command -v go >/dev/null || { echo "Go 1.27+ is needed to build the engine, see https://go.dev/dl" >&2; exit 1; }
command -v xcrun >/dev/null || { echo "Run this on macOS with Xcode installed (xcrun not found)" >&2; exit 1; }

# The Go version is part of the hash so a toolchain upgrade rebuilds the engine.
hash=$({ cd "$src" && cat go.mod go.sum ./*.go ./capi/*.go "$root/scripts/build-engine.sh" && go version; } | shasum -a 256 | cut -d' ' -f1)
if [[ -d $out/LanyardWG.xcframework && -f $stamp && $(cat "$stamp") == "$hash" ]]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out"

# One static library for the iPhone. The simulator slices are added in a later
# commit.
sdk=iphoneos
arch=arm64
target=arm64-apple-ios17.0
dir=$out/$sdk-$arch
sysroot=$(xcrun --sdk "$sdk" --show-sdk-path)
mkdir -p "$dir" "$out/$sdk/Headers"
CGO_ENABLED=1 GOOS=ios GOARCH=$arch \
    CC="$(xcrun --sdk "$sdk" -f clang) -isysroot $sysroot -target $target" \
    CGO_CFLAGS="-isysroot $sysroot -target $target" \
    CGO_LDFLAGS="-isysroot $sysroot -target $target" \
    go -C "$src/capi" build -buildmode=c-archive -trimpath -ldflags=-w -o "$dir/liblanyard.a" .

cp "$dir/liblanyard.h" "$out/$sdk/Headers/LanyardWG.h"
cat > "$out/$sdk/Headers/module.modulemap" <<'EOF'
module LanyardWG {
    header "LanyardWG.h"
    link "resolv"
    export *
}
EOF
cp "$dir/liblanyard.a" "$out/$sdk/"

xcodebuild -create-xcframework \
    -library "$out/$sdk/liblanyard.a" -headers "$out/$sdk/Headers" \
    -output "$out/LanyardWG.xcframework" >/dev/null
rm -rf "$out"/iphoneos*
echo "$hash" > "$stamp"
echo "Built engine/build/LanyardWG.xcframework"

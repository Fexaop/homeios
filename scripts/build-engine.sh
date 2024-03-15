#!/usr/bin/env bash
# Builds engine/ (Go) into engine/build/LanyardWG.xcframework for the iPhone and
# the simulator. xcodegen runs it before generating the Xcode project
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

# One static library per platform and architecture. Go's iOS support covers the
# simulator too, as long as the C compiler is told which target to build for.
build() {
    local sdk=$1 arch=$2 target=$3 dir=$out/$1-$2
    local sysroot
    sysroot=$(xcrun --sdk "$sdk" --show-sdk-path)
    mkdir -p "$dir"
    CGO_ENABLED=1 GOOS=ios GOARCH=$arch \
        CC="$(xcrun --sdk "$sdk" -f clang) -isysroot $sysroot -target $target" \
        CGO_CFLAGS="-isysroot $sysroot -target $target" \
        CGO_LDFLAGS="-isysroot $sysroot -target $target" \
        go -C "$src/capi" build -buildmode=c-archive -trimpath -ldflags=-w -o "$dir/liblanyard.a" .
}

build iphoneos arm64 arm64-apple-ios17.0
build iphonesimulator arm64 arm64-apple-ios17.0-simulator
build iphonesimulator amd64 x86_64-apple-ios17.0-simulator

for platform in iphoneos iphonesimulator; do
    mkdir -p "$out/$platform/Headers"
    cp "$out/$platform-arm64/liblanyard.h" "$out/$platform/Headers/LanyardWG.h"
    cat > "$out/$platform/Headers/module.modulemap" <<'EOF'
module LanyardWG {
    header "LanyardWG.h"
    link "resolv"
    export *
}
EOF
done

cp "$out/iphoneos-arm64/liblanyard.a" "$out/iphoneos/"
lipo -create "$out/iphonesimulator-arm64/liblanyard.a" "$out/iphonesimulator-amd64/liblanyard.a" \
    -output "$out/iphonesimulator/liblanyard.a"

xcodebuild -create-xcframework \
    -library "$out/iphoneos/liblanyard.a" -headers "$out/iphoneos/Headers" \
    -library "$out/iphonesimulator/liblanyard.a" -headers "$out/iphonesimulator/Headers" \
    -output "$out/LanyardWG.xcframework" >/dev/null
rm -rf "$out"/iphoneos* "$out"/iphonesimulator*
echo "$hash" > "$stamp"
echo "Built engine/build/LanyardWG.xcframework"

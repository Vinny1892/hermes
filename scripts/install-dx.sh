#!/usr/bin/env sh
# Install the pinned dioxus-cli (`dx`) from the official GitHub release,
# verifying the tarball against a checksum pinned in this file.
#
# Single source of truth for the dx version used by CI and the Dockerfile.
# DX_VERSION must equal the `dioxus` version in Cargo.lock (CI enforces it).
#
# Usage: scripts/install-dx.sh [install-dir]   (default: /usr/local/bin)
set -eu

DX_VERSION=0.7.10

dest="${1:-/usr/local/bin}"

case "$(uname -m)" in
  x86_64 | amd64)
    target=x86_64-unknown-linux-gnu
    sha256=4363e4ed2a3f1eb7f4d38d2d59aed59ce43271c44c16b425e92c89a64761fbe7
    ;;
  aarch64 | arm64)
    target=aarch64-unknown-linux-gnu
    sha256=8f1a17d3218700ffbe15e6540d936a178b2556fc801121a31082e3ba4ab9ef55
    ;;
  *)
    echo "install-dx: unsupported arch $(uname -m)" >&2
    exit 1
    ;;
esac

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

url="https://github.com/DioxusLabs/dioxus/releases/download/v${DX_VERSION}/dx-${target}.tar.gz"
curl -fsSL --retry 3 -o "$tmp/dx.tar.gz" "$url"
echo "${sha256}  $tmp/dx.tar.gz" | sha256sum -c -
tar -xzf "$tmp/dx.tar.gz" -C "$tmp" dx
install -m 0755 "$tmp/dx" "$dest/dx"

"$dest/dx" --version
"$dest/dx" --version | grep -q "^dioxus ${DX_VERSION} " || {
  echo "install-dx: expected dx ${DX_VERSION}" >&2
  exit 1
}

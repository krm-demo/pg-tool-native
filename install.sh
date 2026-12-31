#!/bin/sh
# Installs the native binary of pg-tool (Linux, macOS) from the GitHub releases of krm-demo/pg-tool-native:
#   curl -fsSL https://raw.githubusercontent.com/krm-demo/pg-tool-native/main/install.sh | sh
#   curl -fsSL .../install.sh | sh -s -- 21.103.1                 a given version
#   curl -fsSL .../install.sh | PG_TOOL_BIN=/usr/local/bin sh     another directory (default: ~/.local/bin)
# It downloads one archive, checks its SHA-256 and puts the binary "pg-tool" into the directory. Nothing else is
# changed: if the directory is not in PATH yet, it tells what to add to your shell profile.
set -eu

REPO=${PG_TOOL_REPO:-https://github.com/krm-demo/pg-tool-native}
VERSION=${1:-}
DIR=${PG_TOOL_BIN:-$HOME/.local/bin}

fail() { echo "pg-tool install: $*" >&2; exit 1; }

case "$(uname -s)" in
  Linux)  os=linux ;;
  Darwin) os=macos ;;
  *) fail "no native binary for $(uname -s): on Windows take pg-tool-<version>-windows-x64.zip from $REPO/releases" ;;
esac
case "$(uname -m)" in
  x86_64|amd64)  arch=x64 ;;
  arm64|aarch64) arch=arm64 ;;
  *) fail "no native binary for the processor $(uname -m)" ;;
esac

if [ -z "$VERSION" ]; then
  # the latest release redirects to .../releases/tag/<version>
  VERSION=$(curl -fsSI "$REPO/releases/latest" | tr -d '\r' | sed -n 's|^[Ll]ocation: .*/tag/||p')
  [ -n "$VERSION" ] || fail "could not find the latest release of $REPO"
fi

name="pg-tool-$VERSION-$os-$arch"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
echo "downloading $name.tar.gz"
curl -fsSL -o "$tmp/$name.tar.gz" "$REPO/releases/download/$VERSION/$name.tar.gz" \
  || fail "no $name.tar.gz in the release $VERSION"
curl -fsSL -o "$tmp/checksums.txt" "$REPO/releases/download/$VERSION/pg-tool-$VERSION-checksums.txt" \
  || fail "no checksums in the release $VERSION"

expected=$(awk -v f="$name.tar.gz" '$2 == f {print $1}' "$tmp/checksums.txt")
if command -v sha256sum > /dev/null; then actual=$(sha256sum "$tmp/$name.tar.gz" | cut -d' ' -f1)
else actual=$(shasum -a 256 "$tmp/$name.tar.gz" | cut -d' ' -f1); fi
[ -n "$expected" ] && [ "$expected" = "$actual" ] || fail "the SHA-256 of $name.tar.gz does not match the release"

tar -xzf "$tmp/$name.tar.gz" -C "$tmp"
mkdir -p "$DIR"
install -m 755 "$tmp/$name/pg-tool" "$DIR/pg-tool"
echo "installed $DIR/pg-tool"
"$DIR/pg-tool" --version

case ":$PATH:" in
  *":$DIR:"*) ;;
  *) echo
     echo "$DIR is not in PATH yet. Add this line to your shell profile (~/.zshrc, ~/.bashrc) and open a new terminal:"
     echo "  export PATH=\"$DIR:\$PATH\"" ;;
esac

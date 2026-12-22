#!/usr/bin/env bash
# Fetches every dependency needed to build, run and test the desktop apps and the site, into
# user-scoped folders, pinned and digest-checked against dependencies.lock.json.
# Idempotent: a second run reuses what is already verified. Stops at the first real failure.
#   ./download-dependencies.sh            fetch Node.js, then npm ci in each app and the site
#   ./download-dependencies.sh --silent   same, with less output
#   ./download-dependencies.sh --gitlab   also run yarn install for the GitLab frontend (large)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCK="$ROOT/dependencies.lock.json"
SILENT=0; GITLAB=0
for arg in "$@"; do
  case "$arg" in
    --silent|-s) SILENT=1 ;;
    --gitlab) GITLAB=1 ;;
    *) echo "[FAIL] Unknown option: $arg" >&2; exit 2 ;;
  esac
done
phase() { echo "[PHASE] $1"; }
info() { [ "$SILENT" = 1 ] || echo "[INFO] $1"; }
fail() { echo "[FAIL] $1" >&2; exit 1; }
json() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {'d': d}))" "$LOCK" "$1"; }

phase "Node.js"
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) PLATFORM=linux-x64 ;;
  Darwin-x86_64) PLATFORM=darwin-x64 ;;
  Darwin-arm64) PLATFORM=darwin-arm64 ;;
  *) fail "No pinned Node.js for $(uname -s) $(uname -m)." ;;
esac
VERSION="$(json "d['node']['version']")"
FILE="$(json "d['node']['files']['$PLATFORM']['name']")"
WANT="$(json "d['node']['files']['$PLATFORM']['sha256']")"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/material-gitlab"
NODE_DIR="$CACHE/node-v$VERSION-$PLATFORM"
if [ -x "$NODE_DIR/bin/node" ] && [ "$(cat "$NODE_DIR/.sha256" 2>/dev/null)" = "$WANT" ]; then
  info "Node.js $VERSION already verified in $NODE_DIR"
else
  mkdir -p "$CACHE"
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  info "Downloading $FILE"
  curl -fsSL --retry 3 -o "$TMP/$FILE" "$(json "d['node']['source']")$FILE" || fail "Could not download $FILE."
  GOT="$(sha256sum "$TMP/$FILE" 2>/dev/null | cut -d' ' -f1 || shasum -a 256 "$TMP/$FILE" | cut -d' ' -f1)"
  [ "$GOT" = "$WANT" ] || fail "SHA-256 mismatch for $FILE (expected $WANT, got $GOT)."
  mkdir -p "$TMP/x"; tar -xf "$TMP/$FILE" -C "$TMP/x"
  rm -rf "$NODE_DIR"; mv "$TMP/x/${FILE%.tar.*}" "$NODE_DIR"
  echo "$WANT" > "$NODE_DIR/.sha256"
  info "Installed Node.js $VERSION to $NODE_DIR"
fi
export PATH="$NODE_DIR/bin:$PATH"

phase "npm packages"
for i in $(json "' '.join(str(n) for n in range(len(d['npmProjects'])))"); do
  DIR="$(json "d['npmProjects'][$i]['dir']")"
  info "npm ci in $DIR"
  (cd "$ROOT/$DIR" && npm ci --no-audit --no-fund $([ "$SILENT" = 1 ] && echo --silent)) || fail "npm ci failed in $DIR."
done

if [ "$GITLAB" = 1 ]; then
  phase "GitLab frontend packages"
  corepack enable --install-directory "$NODE_DIR/bin" yarn >/dev/null 2>&1 || true
  (cd "$ROOT" && yarn install --frozen-lockfile $([ "$SILENT" = 1 ] && echo --silent)) || fail "yarn install failed."
fi

echo "[OK] Dependencies are ready. Node.js $VERSION is at $NODE_DIR/bin."

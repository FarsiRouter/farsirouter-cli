#!/usr/bin/env bash
# FarsiRouter CLI installer (MIT License)
#
#   curl -fsSL https://farsirouter.ir/install | bash
#
# Downloads the official Kilo CLI (https://github.com/Kilo-Org/kilocode, MIT)
# into ~/.farsirouter and installs a `farsirouter` command that runs it with
# FarsiRouter as the only model provider. Nothing outside ~/.farsirouter is
# touched except one PATH line in your shell profile.
#
# Options (environment variables):
#   FARSIROUTER_API_KEY         use this key instead of asking (sk-fr-...)
#   FARSIROUTER_HOME            install directory          (default ~/.farsirouter)
#   FARSIROUTER_MIRROR          base URL for the Kilo release files, laid out
#                               as <mirror>/v<version>/kilo-<target>.<ext>
#                               (default: GitHub releases)
#   FARSIROUTER_KILO_VERSION    Kilo CLI version           (default: the tested one below)
#   FARSIROUTER_NO_MODIFY_PATH  set to 1 to leave shell profiles alone
#
# Kilo Code is a trademark of its owners; FarsiRouter is not affiliated with it.

set -euo pipefail

# Tested Kilo version and the SHA-256 of its release files. The checksums are
# pinned here, so a mirror cannot hand out a modified binary.
PINNED_VERSION="7.8.40"
pinned_sha256() {
  case "$1" in
    kilo-darwin-arm64.zip) echo 16beea276f77d678d3eb4209e2e627747a8319f785deaf7152cdc8ab7fc51feb ;;
    kilo-darwin-x64-baseline.zip) echo e035464ef6ac051c6b41ec45dcedd18b3940e9cd483139892576c1f140c66ced ;;
    kilo-darwin-x64.zip) echo 3d2112009592171228d32b5f09dc442fa06dd11759e1a9c61e79d305049f4da6 ;;
    kilo-linux-arm64-musl.tar.gz) echo 48013507cbe50dfb992aa31d0c67024433c6753765b98b948b014eff7d938312 ;;
    kilo-linux-arm64.tar.gz) echo 3e7b140cd446c09b1f48589085d7b4b975889e37255eb4d71ebf80b506f54661 ;;
    kilo-linux-x64-baseline-musl.tar.gz) echo 58694e9111213242e924dab4b754f83e2c5d9d4c8635058a17f6910f669b587b ;;
    kilo-linux-x64-baseline.tar.gz) echo b99e39784d8c1f9c18cf0fcabd5b425e5ce5ab68101e67a044393c64908fd656 ;;
    kilo-linux-x64-musl.tar.gz) echo 00f1e06351ba1a7d022357fcfa1e3ff819d5abb2ae5751ba9e8004dd69128dbe ;;
    kilo-linux-x64.tar.gz) echo 5ccdd8972f1b57306c28e613a1810b87a95224d966b381897a12bdae4d9bf0d1 ;;
  esac
}

SITE_URL="${FARSIROUTER_SITE:-https://farsirouter.ir}"
API_BASE="${FARSIROUTER_API_BASE:-https://api.farsirouter.ir/v1}"
FR_HOME="${FARSIROUTER_HOME:-$HOME/.farsirouter}"
MIRROR="${FARSIROUTER_MIRROR:-https://github.com/Kilo-Org/kilocode/releases/download}"
MIRROR="${MIRROR%/}"
VERSION="${FARSIROUTER_KILO_VERSION:-$PINNED_VERSION}"
VERSION="${VERSION#v}"

if [ -t 1 ]; then
  BOLD=$'\033[1m' DIM=$'\033[2m' RED=$'\033[31m' GREEN=$'\033[32m' YELLOW=$'\033[33m' CYAN=$'\033[36m' NC=$'\033[0m'
else
  BOLD="" DIM="" RED="" GREEN="" YELLOW="" CYAN="" NC=""
fi

say() { printf '%s\n' "$*"; }
step() { printf '%s==>%s %s\n' "$CYAN" "$NC" "$*"; }
warn() { printf '%swarning:%s %s\n' "$YELLOW" "$NC" "$*" >&2; }
die() { printf '%serror:%s %s\n' "$RED" "$NC" "$*" >&2; exit 1; }

need() { command -v "$1" >/dev/null 2>&1 || die "'$1' is required but not installed."; }

# ---------------------------------------------------------------- platform

detect_target() {
  local os arch
  case "$(uname -s)" in
    Darwin) os=darwin ;;
    Linux) os=linux ;;
    MINGW* | MSYS* | CYGWIN*) die "Windows is not supported by this script yet. Use WSL: https://learn.microsoft.com/windows/wsl/install" ;;
    *) die "Unsupported OS: $(uname -s)" ;;
  esac

  case "$(uname -m)" in
    x86_64 | amd64) arch=x64 ;;
    arm64 | aarch64) arch=arm64 ;;
    *) die "Unsupported CPU: $(uname -m)" ;;
  esac

  # An x64 shell under Rosetta on Apple Silicon: use the native build.
  if [ "$os" = darwin ] && [ "$arch" = x64 ] && [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)" = 1 ]; then
    arch=arm64
  fi

  local baseline=false musl=false
  if [ "$arch" = x64 ]; then
    if [ "$os" = linux ]; then
      grep -qwi avx2 /proc/cpuinfo 2>/dev/null || baseline=true
    else
      [ "$(sysctl -n hw.optional.avx2_0 2>/dev/null || echo 0)" = 1 ] || baseline=true
    fi
  fi
  if [ "$os" = linux ]; then
    if [ -f /etc/alpine-release ] || (ldd --version 2>&1 | grep -qi musl); then musl=true; fi
  fi

  TARGET="$os-$arch"
  [ "$baseline" = true ] && TARGET="$TARGET-baseline"
  [ "$musl" = true ] && TARGET="$TARGET-musl"
  if [ "$os" = linux ]; then EXT=tar.gz; else EXT=zip; fi
  ASSET="kilo-$TARGET.$EXT"
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}

# ---------------------------------------------------------------- download

install_kilo() {
  local current=""
  [ -f "$FR_HOME/kilo/VERSION" ] && current="$(cat "$FR_HOME/kilo/VERSION")"
  if [ "$current" = "$VERSION" ] && [ -x "$FR_HOME/kilo/kilo" ]; then
    step "Kilo CLI $VERSION is already installed"
    return
  fi

  local tmp url expected actual
  tmp="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp'" EXIT

  url="$MIRROR/v$VERSION/$ASSET"
  step "Downloading Kilo CLI $VERSION ($TARGET)"
  say "    ${DIM}$url${NC}"
  curl -fL --retry 3 --connect-timeout 20 --progress-bar -o "$tmp/$ASSET" "$url" ||
    die "Download failed. If GitHub is blocked for you, set FARSIROUTER_MIRROR (see $SITE_URL/docs/integrations/cli)."

  if [ "$VERSION" = "$PINNED_VERSION" ]; then
    expected="$(pinned_sha256 "$ASSET")"
  else
    expected="$(curl -fsSL --retry 2 "$MIRROR/v$VERSION/kilo-cli-SHA256SUMS" 2>/dev/null | awk -v f="$ASSET" '$2 == f {print $1}')" || true
  fi
  [ -n "$expected" ] || die "No checksum known for $ASSET $VERSION; refusing to install."
  actual="$(sha256_of "$tmp/$ASSET")"
  [ "$actual" = "$expected" ] || die "Checksum mismatch for $ASSET (expected $expected, got $actual)."

  mkdir -p "$tmp/x"
  if [ "$EXT" = tar.gz ]; then tar -xzf "$tmp/$ASSET" -C "$tmp/x"; else unzip -q "$tmp/$ASSET" -d "$tmp/x"; fi
  [ -f "$tmp/x/kilo" ] || die "Unexpected archive layout: no 'kilo' binary inside $ASSET."
  chmod 755 "$tmp/x/kilo"
  printf '%s\n' "$VERSION" >"$tmp/x/VERSION"

  mkdir -p "$FR_HOME"
  rm -rf "$FR_HOME/kilo.old"
  [ -d "$FR_HOME/kilo" ] && mv "$FR_HOME/kilo" "$FR_HOME/kilo.old"
  mv "$tmp/x" "$FR_HOME/kilo"
  rm -rf "$FR_HOME/kilo.old"
}

# ---------------------------------------------------------------- branding

# Kilo TUI plugin that replaces the home-screen logo with FARSIROUTER block
# letters and a "Powered by Kilo Code" tagline. Loaded via KILO_TUI_CONFIG.
write_branding() {
  cat >"$FR_HOME/logo.tsx" <<'LOGO'
import { useTerminalDimensions } from "@opentui/solid"
import { createMemo } from "solid-js"

const LOGO_TEXT = "FARSIROUTER"
const TAGLINE = "Powered by Kilo Code"

function hex(v: number) {
  return v.toString(16).padStart(2, "0")
}

// 0.25 tint of primary over the background, like Kilo's logo shadow.
function shadowColor(primary: { toInts(): [number, number, number, number] }, background: {
  toInts(): [number, number, number, number]
}) {
  const [pr, pg, pb] = primary.toInts()
  const [br, bg, bb] = background.toInts()
  const mix = (a: number, b: number) => Math.round(a * 0.25 + b * 0.75)
  return `#${hex(mix(pr, br))}${hex(mix(pg, bg))}${hex(mix(pb, bb))}`
}

function Logo(props: { api: any }) {
  const size = useTerminalDimensions()
  const font = createMemo(() => {
    const width = size().width
    if (width >= 100) return "block"
    if (width >= 56) return "grid"
    return "tiny"
  })
  const theme = props.api.theme.current

  return (
    <box flexDirection="column" alignItems="center">
      <ascii_font
        text={LOGO_TEXT}
        font={font()}
        color={[theme.primary, shadowColor(theme.primary, theme.background)]}
        selectable={false}
      />
      <box height={1} />
      <text fg={theme.textMuted} selectable={false}>
        {TAGLINE}
      </text>
    </box>
  )
}

const tui = async (api: any) => {
  api.slots.register({
    order: 0,
    slots: {
      home_logo() {
        return <Logo api={api} />
      },
    },
  })
}

export default { id: "farsirouter-logo", tui }
LOGO
}

# ---------------------------------------------------------------- wrapper

write_wrapper() {
  mkdir -p "$FR_HOME/bin"
  local out="$FR_HOME/bin/farsirouter"
  {
    printf '#!/usr/bin/env bash\n'
    printf '# Generated by %s/install (MIT). Re-run `farsirouter update` to refresh.\n' "$SITE_URL"
    printf 'FR_SITE="${FARSIROUTER_SITE:-%s}"\n' "$SITE_URL"
    printf 'FR_API="${FARSIROUTER_API_BASE:-%s}"\n' "$API_BASE"
    cat <<'WRAPPER'
set -euo pipefail
FR_HOME="${FARSIROUTER_HOME:-$(cd "$(dirname "$0")/.." && pwd)}"
KEY_FILE="$FR_HOME/api_key"
CONFIG="$FR_HOME/config.json"
LOGO="$FR_HOME/logo.tsx"
TUI_CONFIG="$FR_HOME/tui.json"

die() { printf 'farsirouter: %s\n' "$*" >&2; exit 1; }

read_key() {
  if [ -n "${FARSIROUTER_API_KEY:-}" ]; then printf '%s' "$FARSIROUTER_API_KEY"
  elif [ -f "$KEY_FILE" ]; then tr -d '[:space:]' <"$KEY_FILE"; fi
}

# Download the model list as a ready Kilo config (narrowed to the key's allowed models).
refresh_config() {
  local key="$1" tmp
  local code
  tmp="$(mktemp "$FR_HOME/config.XXXXXX")"
  code="$(curl -sS --connect-timeout 10 --max-time 30 -H "Authorization: Bearer $key" -o "$tmp" -w '%{http_code}' "$FR_API/cli/kilo" 2>/dev/null)" || code=000
  if [ "$code" = 200 ]; then
    mv "$tmp" "$CONFIG"
    return 0
  fi
  rm -f "$tmp"
  case "$code" in
    401 | 403) printf 'The API key was rejected.\n' >&2 ;;
    000) printf 'Cannot reach %s (network or DNS problem).\n' "$FR_API" >&2 ;;
    *) printf 'Unexpected answer from %s/cli/kilo (HTTP %s).\n' "$FR_API" "$code" >&2 ;;
  esac
  return 1
}

login() {
  { : </dev/tty; } 2>/dev/null || die "no terminal to read the key from; set FARSIROUTER_API_KEY instead"
  printf 'Create an API key at %s/keys\n' "$FR_SITE" >/dev/tty
  local key=""
  while :; do
    printf 'Paste your FarsiRouter API key (sk-fr-..., empty to cancel): ' >/dev/tty
    IFS= read -rs key </dev/tty || die "cancelled"
    printf '\n' >/dev/tty
    key="$(printf '%s' "$key" | tr -d '[:space:]')"
    case "$key" in
      "") die "no key entered" ;;
      sk-fr-*) ;;
      *) printf 'That does not look like a FarsiRouter key.\n' >/dev/tty; continue ;;
    esac
    if refresh_config "$key"; then break; fi
    printf 'Try again, or press Enter to cancel.\n' >/dev/tty
  done
  (umask 077 && printf '%s\n' "$key" >"$KEY_FILE")
  chmod 600 "$KEY_FILE"
  printf 'Saved. Run `farsirouter` to start.\n' >/dev/tty
}

uninstall() {
  printf 'Remove %s and the farsirouter PATH lines from your shell profiles? [y/N] ' "$FR_HOME" >/dev/tty
  local answer=""
  IFS= read -r answer </dev/tty || true
  case "$answer" in y | Y | yes) ;; *) die "cancelled" ;; esac
  local rc
  for rc in "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile" "$HOME/.config/fish/config.fish"; do
    [ -f "$rc" ] && grep -q '# farsirouter' "$rc" && sed -i.farsirouter-bak '/# farsirouter$/d' "$rc" && rm -f "$rc.farsirouter-bak"
  done
  rm -rf "$FR_HOME"
  printf 'FarsiRouter CLI removed. Your Kilo sessions in ~/.local/share/kilo were kept.\n'
}

case "${1:-}" in
  login) login; exit ;;
  logout) rm -f "$KEY_FILE"; printf 'Key removed.\n'; exit ;;
  update | upgrade) curl -fsSL "$FR_SITE/install" | bash; exit ;;
  uninstall) uninstall; exit ;;
  refresh)
    key="$(read_key)"; [ -n "$key" ] || die "no API key; run: farsirouter login"
    refresh_config "$key" || exit 1
    printf 'Model list updated.\n'; exit ;;
  help)
    cat <<'HELP'
farsirouter              start the coding agent in the current directory
farsirouter help         this list
farsirouter login        save (or change) your API key
farsirouter logout       delete the saved key
farsirouter refresh      re-download the model list
farsirouter update       update FarsiRouter CLI and Kilo
farsirouter uninstall    remove everything
Any other arguments go to Kilo CLI (see: farsirouter --help).
HELP
    exit ;;
esac

key="$(read_key)"
if [ -z "$key" ]; then
  login
  key="$(read_key)"
fi
[ -f "$CONFIG" ] || refresh_config "$key" || die "could not download the model list from $FR_API"

# Refresh the model list in the background once a day.
if [ -n "$(find "$CONFIG" -mtime +0 2>/dev/null)" ]; then
  (refresh_config "$key" >/dev/null 2>&1 &)
fi

export FARSIROUTER_API_KEY="$key"
export KILO_CONFIG="$CONFIG"
export KILO_TELEMETRY_LEVEL=off
export KILO_DISABLE_AUTOUPDATE=1
export KILO_DISABLE_MODELS_FETCH=1

# FarsiRouter logo (only when not already configured and the plugin exists).
if [ -z "${KILO_TUI_CONFIG:-}" ] && [ -f "$LOGO" ]; then
  printf '{"plugin":["file://%s"]}\n' "$(printf '%s' "$LOGO" | sed 's/ /%20/g')" >"$TUI_CONFIG"
  export KILO_TUI_CONFIG="$TUI_CONFIG"
fi
exec "$FR_HOME/kilo/kilo" "$@"
WRAPPER
  } >"$out.tmp"
  chmod 755 "$out.tmp"
  mv "$out.tmp" "$out"
}

# ---------------------------------------------------------------- key + models

setup_key() {
  local key="${FARSIROUTER_API_KEY:-}"
  if [ -n "$key" ]; then
    (umask 077 && printf '%s\n' "$key" >"$FR_HOME/api_key")
  fi
  if [ -s "$FR_HOME/api_key" ]; then
    step "Downloading the model list"
    FARSIROUTER_API_KEY="" "$FR_HOME/bin/farsirouter" refresh >/dev/null ||
      warn "Model list not downloaded. Fix the problem above, then run: farsirouter login"
  elif { : </dev/tty; } 2>/dev/null; then
    step "Connecting your FarsiRouter account"
    "$FR_HOME/bin/farsirouter" login || warn "Skipped. Run later: farsirouter login"
  else
    warn "No terminal for the API key prompt. Run later: farsirouter login"
  fi
}

# ---------------------------------------------------------------- PATH

add_to_path() {
  local dir="$FR_HOME/bin"
  if [ -n "${GITHUB_PATH:-}" ]; then printf '%s\n' "$dir" >>"$GITHUB_PATH"; fi
  [ "${FARSIROUTER_NO_MODIFY_PATH:-0}" = 1 ] && return
  case ":$PATH:" in *":$dir:"*) return ;; esac

  local shell_name rc line
  shell_name="$(basename "${SHELL:-bash}")"
  case "$shell_name" in
    fish)
      rc="$HOME/.config/fish/config.fish"
      line="fish_add_path \"$dir\" # farsirouter"
      ;;
    zsh)
      rc="${ZDOTDIR:-$HOME}/.zshrc"
      line="export PATH=\"$dir:\$PATH\" # farsirouter"
      ;;
    bash)
      if [ "$(uname -s)" = Darwin ]; then rc="$HOME/.bash_profile"; else rc="$HOME/.bashrc"; fi
      line="export PATH=\"$dir:\$PATH\" # farsirouter"
      ;;
    *)
      rc="$HOME/.profile"
      line="export PATH=\"$dir:\$PATH\" # farsirouter"
      ;;
  esac
  mkdir -p "$(dirname "$rc")"
  touch "$rc"
  if ! grep -qF "$line" "$rc"; then
    printf '\n%s\n' "$line" >>"$rc"
    step "Added $dir to PATH in $rc"
  fi
  NEW_SHELL_HINT="$rc"
}

# ---------------------------------------------------------------- main

main() {
  need curl
  detect_target
  if [ "$EXT" = zip ]; then need unzip; else need tar; fi
  command -v sha256sum >/dev/null 2>&1 || need shasum

  say "${BOLD}FarsiRouter CLI${NC} ${DIM}(Kilo CLI $VERSION, $TARGET)${NC}"
  install_kilo
  write_wrapper
  write_branding
  NEW_SHELL_HINT=""
  add_to_path
  setup_key

  say ""
  say "${GREEN}${BOLD}Done.${NC} Open a project folder and run:"
  say ""
  if [ -n "$NEW_SHELL_HINT" ]; then
    say "    ${BOLD}source $NEW_SHELL_HINT${NC}   ${DIM}(or open a new terminal)${NC}"
  fi
  say "    ${BOLD}farsirouter${NC}"
  say ""
  say "${DIM}More: farsirouter help · docs: $SITE_URL/docs/integrations/cli${NC}"
}

main "$@"

#!/usr/bin/env bash
# install.sh - installer for dps (Coolify-Aware Docker Process Viewer)
# https://github.com/alfannite/alias-command-clfy
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | CMD_NAME=cps bash
#   ./install.sh                      # from a local clone
#
# Environment:
#   CMD_NAME  command name to install (default: dps)
#   FORCE=1   overwrite an existing file with the same name that is not dps

set -euo pipefail

REPO="alfannite/alias-command-clfy"
BRANCH="main"
RAW_URL="https://raw.githubusercontent.com/${REPO}/${BRANCH}/bin/dps"
SYSTEM_DIR="/usr/local/bin"
USER_DIR="${HOME:-/root}/.local/bin"
MARKER="dps-coolify-marker"
RC_BEGIN="# >>> dps-coolify >>>"
RC_END="# <<< dps-coolify <<<"

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_B=$'\033[1;34m'; C_Y=$'\033[1;33m'; C_R=$'\033[1;31m'; C_G=$'\033[1;32m'; C_0=$'\033[0m'
else
  C_B=""; C_Y=""; C_R=""; C_G=""; C_0=""
fi
info() { printf '%s==>%s %s\n' "$C_B" "$C_0" "$*"; }
ok()   { printf '%s[ok]%s %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '%s[warn]%s %s\n' "$C_Y" "$C_0" "$*" >&2; }
die()  { printf '%s[error]%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }

SUDO=""
as_root() {
  if [ -n "$SUDO" ]; then sudo -- "$@"; else "$@"; fi
}

validate_cmd_name() {
  local name="$1"
  # Plain file name only: no '/', no '..', no leading '-' or '.', max 64 chars.
  if ! [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || [[ "$name" == *..* ]]; then
    die "Invalid CMD_NAME '${name}'. Allowed: letters, digits, '.', '_', '-' (must start with a letter/digit, max 64 chars, no '..')."
  fi
}

check_prerequisites() {
  [ "$(uname -s)" = "Linux" ] || warn "dps is designed for Linux; continuing anyway."
  command -v python3 >/dev/null 2>&1 \
    || die "python3 not found. Install it first (e.g. 'sudo apt install python3')."
  python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' \
    || die "Python 3.8+ is required (found: $(python3 -V 2>&1))."
  command -v docker >/dev/null 2>&1 \
    || warn "docker not found in PATH. dps needs the Docker CLI at runtime."
}

fetch_source() {
  local dest="$1" script_path script_dir=""
  script_path="${BASH_SOURCE[0]:-}"
  if [ -n "$script_path" ] && [ -f "$script_path" ]; then
    script_dir="$(cd "$(dirname "$script_path")" && pwd)"
  fi
  if [ -n "$script_dir" ] && [ -f "$script_dir/bin/dps" ]; then
    info "Using local copy: $script_dir/bin/dps"
    cp -- "$script_dir/bin/dps" "$dest"
  elif command -v curl >/dev/null 2>&1; then
    info "Downloading $RAW_URL"
    curl -fsSL --retry 3 -o "$dest" "$RAW_URL" || die "Download failed: $RAW_URL"
  elif command -v wget >/dev/null 2>&1; then
    info "Downloading $RAW_URL"
    wget -qO "$dest" "$RAW_URL" || die "Download failed: $RAW_URL"
  else
    die "curl or wget is required to download dps."
  fi

  [ -s "$dest" ] || die "Downloaded file is empty."
  head -n 1 "$dest" | grep -q '^#!/usr/bin/env python3' || die "Downloaded file is not a valid dps script."
  grep -qF "$MARKER" "$dest" || die "Downloaded file is not a valid dps script (marker missing)."
  python3 -c 'import ast, sys; ast.parse(open(sys.argv[1], "rb").read())' "$dest" \
    || die "Syntax check of the downloaded script failed."
}

choose_target_dir() {
  if [ "$(id -u)" -eq 0 ]; then
    TARGET_DIR="$SYSTEM_DIR"
  elif [ -d "$SYSTEM_DIR" ] && [ -w "$SYSTEM_DIR" ]; then
    TARGET_DIR="$SYSTEM_DIR"
  elif command -v sudo >/dev/null 2>&1; then
    TARGET_DIR="$SYSTEM_DIR"
    SUDO="sudo"
    info "Root privileges required for $SYSTEM_DIR; using sudo."
  else
    TARGET_DIR="$USER_DIR"
    warn "Not root and sudo is unavailable: installing to $USER_DIR instead."
  fi

  if [ -e "$TARGET_DIR" ] && [ ! -d "$TARGET_DIR" ]; then
    die "$TARGET_DIR exists but is not a directory."
  fi
  if [ ! -d "$TARGET_DIR" ]; then
    info "Creating $TARGET_DIR"
    as_root mkdir -p -- "$TARGET_DIR"
  fi
}

check_existing() {
  local target="$1"
  if [ -e "$target" ] || [ -L "$target" ]; then
    if grep -qF "$MARKER" "$target" 2>/dev/null; then
      info "Existing installation found at $target: updating."
    elif [ "${FORCE:-0}" = "1" ]; then
      warn "Overwriting existing $target (FORCE=1)."
    else
      die "$target already exists and is not dps. Use another CMD_NAME, or FORCE=1 to overwrite."
    fi
  fi
}

ensure_user_path() {
  # Only used for the ~/.local/bin fallback.
  case ":${PATH}:" in *":${USER_DIR}:"*) return 0 ;; esac
  local rc="${HOME}/.bashrc"
  if [ -f "$rc" ] && grep -qF "$RC_BEGIN" "$rc"; then
    return 0
  fi
  info "Adding $USER_DIR to PATH in $rc"
  # Ensure the block starts on its own line without adding blank lines,
  # so uninstall.sh can restore the file byte-for-byte.
  if [ -s "$rc" ] && [ -n "$(tail -c 1 "$rc")" ]; then
    printf '\n' >>"$rc"
  fi
  {
    printf '%s\n' "$RC_BEGIN"
    # shellcheck disable=SC2016  # $HOME/$PATH must expand at shell startup.
    printf '%s\n' 'export PATH="$HOME/.local/bin:$PATH"'
    printf '%s\n' "$RC_END"
  } >>"$rc"
  warn "Open a new shell or run: source ~/.bashrc"
}

warn_shadowing() {
  local name="$1" target="$2" resolved rc pattern
  resolved="$(type -P "$name" 2>/dev/null || true)"
  if [ -n "$resolved" ] && [ "$resolved" != "$target" ]; then
    warn "Another '$name' at $resolved comes first in PATH and will shadow $target."
  fi
  pattern="^[[:space:]]*alias[[:space:]]+${name//./\\.}="
  for rc in "${HOME}/.bashrc" "${HOME}/.bash_aliases" "${HOME}/.zshrc"; do
    if [ -f "$rc" ] && grep -qE "$pattern" "$rc"; then
      warn "An alias '$name' is defined in $rc and will override the installed command. Remove it."
    fi
  done
}

main() {
  local cmd_name="${CMD_NAME:-dps}" tmp_dir src target tmp_target
  validate_cmd_name "$cmd_name"
  check_prerequisites

  tmp_dir="$(mktemp -d)"
  # shellcheck disable=SC2064  # expand tmp_dir now.
  trap "rm -rf -- '$tmp_dir'" EXIT
  src="$tmp_dir/dps"
  fetch_source "$src"

  choose_target_dir
  target="$TARGET_DIR/$cmd_name"
  check_existing "$target"

  # Install atomically: write a temp file in the same dir, then rename.
  tmp_target="$TARGET_DIR/.${cmd_name}.tmp.$$"
  as_root install -m 0755 -- "$src" "$tmp_target"
  as_root mv -f -- "$tmp_target" "$target"
  ok "Installed $target ($("$target" --version 2>/dev/null || echo 'version unknown'))"

  if [ "$TARGET_DIR" = "$USER_DIR" ]; then
    ensure_user_path
  fi
  warn_shadowing "$cmd_name" "$target"

  printf '\n  Run: %s%s%s        (help: %s -h)\n\n' "$C_G" "$cmd_name" "$C_0" "$cmd_name"
}

main "$@"

#!/usr/bin/env bash
# uninstall.sh - remove dps (Coolify-Aware Docker Process Viewer)
# https://github.com/alfannite/alias-command-clfy
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/uninstall.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/uninstall.sh | CMD_NAME=cps bash
#   ./uninstall.sh                    # from a local clone
#
# Environment:
#   CMD_NAME  remove only this command name. If unset, every dps copy found in
#             /usr/local/bin and ~/.local/bin is removed (identified by marker).
#   FORCE=1   with CMD_NAME: remove the file even if it is not recognised as dps

set -euo pipefail

SYSTEM_DIR="/usr/local/bin"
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

validate_cmd_name() {
  local name="$1"
  if ! [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || [[ "$name" == *..* ]]; then
    die "Invalid CMD_NAME '${name}'. Allowed: letters, digits, '.', '_', '-' (must start with a letter/digit, max 64 chars, no '..')."
  fi
}

# Home directories to clean: the current user, plus the invoking user under sudo.
user_homes() {
  local h
  printf '%s\n' "${HOME:-}"
  if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
    h="$(getent passwd "$SUDO_USER" 2>/dev/null | cut -d: -f6 || true)"
    if [ -n "$h" ]; then
      printf '%s\n' "$h"
    fi
  fi
  return 0
}

remove_file() {
  local file="$1" dir
  dir="$(dirname -- "$file")"
  if [ -w "$dir" ]; then
    rm -f -- "$file"
  elif command -v sudo >/dev/null 2>&1; then
    info "Root privileges required to remove $file; using sudo."
    sudo -- rm -f -- "$file"
  else
    die "No permission to remove $file (not root and sudo is unavailable)."
  fi
  ok "Removed $file"
}

clean_rc_file() {
  local rc="$1" tmp n_begin n_end
  [ -f "$rc" ] || return 0
  n_begin="$(grep -cxF "$RC_BEGIN" "$rc" || true)"
  n_end="$(grep -cxF "$RC_END" "$rc" || true)"
  [ "$n_begin" -gt 0 ] || return 0
  if [ "$n_begin" != "$n_end" ]; then
    # Never risk deleting user lines when a marker was edited by hand.
    warn "Unbalanced dps markers in $rc; not modified. Remove the dps-coolify block by hand."
    return 0
  fi
  tmp="$(mktemp)"
  awk -v b="$RC_BEGIN" -v e="$RC_END" '
    $0 == b { skip = 1; next }
    $0 == e { skip = 0; next }
    !skip
  ' "$rc" >"$tmp"
  # Rewrite in place to keep ownership, permissions and symlinks intact.
  cat -- "$tmp" >"$rc"
  rm -f -- "$tmp"
  ok "Removed dps PATH block from $rc"
}

main() {
  local cmd_name="${CMD_NAME:-}" dir file home rc pattern
  local -a dirs=() found=()

  if [ -n "$cmd_name" ]; then
    validate_cmd_name "$cmd_name"
  fi

  dirs+=("$SYSTEM_DIR")
  while IFS= read -r home; do
    if [ -n "$home" ]; then
      dirs+=("$home/.local/bin")
    fi
  done < <(user_homes | sort -u)

  for dir in "${dirs[@]}"; do
    [ -d "$dir" ] || continue
    if [ -n "$cmd_name" ]; then
      file="$dir/$cmd_name"
      if [ -e "$file" ] || [ -L "$file" ]; then
        if grep -qF "$MARKER" "$file" 2>/dev/null || [ "${FORCE:-0}" = "1" ]; then
          found+=("$file")
        else
          warn "Skipping $file: not recognised as dps (use FORCE=1 to remove anyway)."
        fi
      fi
    else
      while IFS= read -r -d '' file; do
        if grep -qF "$MARKER" "$file" 2>/dev/null; then
          found+=("$file")
        fi
      done < <(find "$dir" -maxdepth 1 \( -type f -o -type l \) -print0 2>/dev/null)
    fi
  done

  if [ "${#found[@]}" -eq 0 ]; then
    if [ -n "$cmd_name" ]; then
      info "No dps installation found for \"$cmd_name\"."
    else
      info "No dps installation found."
    fi
  else
    for file in "${found[@]}"; do
      remove_file "$file"
    done
  fi

  # Remove PATH blocks written by install.sh (~/.local/bin fallback).
  while IFS= read -r home; do
    [ -n "$home" ] || continue
    for rc in "$home/.bashrc" "$home/.bash_aliases" "$home/.zshrc" "$home/.profile"; do
      clean_rc_file "$rc"
    done
  done < <(user_homes | sort -u)

  # Warn about manual aliases (never deleted automatically).
  pattern="^[[:space:]]*alias[[:space:]]+${cmd_name:-dps}="
  pattern="${pattern//./\\.}"
  while IFS= read -r home; do
    [ -n "$home" ] || continue
    for rc in "$home/.bashrc" "$home/.bash_aliases" "$home/.zshrc"; do
      if [ -f "$rc" ] && grep -qE "$pattern" "$rc"; then
        warn "Manual alias '${cmd_name:-dps}' still defined in $rc. Remove it by hand if no longer needed."
      fi
    done
  done < <(user_homes | sort -u)

  hash -r 2>/dev/null || true
  ok "Uninstall complete."
}

main "$@"

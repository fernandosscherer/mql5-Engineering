#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]] || [[ "${1:-}" == "-h" ]] || [[ "${1:-}" == "--help" ]]; then
  cat <<'USAGE'
Usage: compile-mql5.sh <file.mq5|file.mqh> [include_dir]

Compile an MQL5 file via MetaEditor CLI when available.
Override compiler path with METAEDITOR_BIN=/path/to/metaeditor64.exe.
Exit codes:
  0  Compilation succeeded (0 errors)
  1  Compilation failed
  2  Invalid usage or source file not found
  3  MetaEditor compiler not found (report COMPILATION NOT EXECUTED)
USAGE
  [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && exit 0 || exit 2
fi

SRC="$1"
INC_DIR="${2:-}"

if [[ ! -f "$SRC" ]]; then
  echo "Source file not found: $SRC" >&2
  exit 2
fi

find_metaeditor() {
  if [[ -n "${METAEDITOR_BIN:-}" ]] && [[ -x "${METAEDITOR_BIN}" || -f "${METAEDITOR_BIN}" ]]; then
    printf '%s\n' "$METAEDITOR_BIN"
    return 0
  fi

  local candidates=(
    "metaeditor64.exe"
    "metaeditor.exe"
    "/c/Program Files/MetaTrader 5/metaeditor64.exe"
    "/mnt/c/Program Files/MetaTrader 5/metaeditor64.exe"
    "$HOME/Applications/MetaTrader 5.app/Contents/SharedSupport/metatrader5/support/metatrader5/drive_c/Program Files/MetaTrader 5/metaeditor64.exe"
    "$HOME/.wine/drive_c/Program Files/MetaTrader 5/metaeditor64.exe"
  )

  local c
  for c in "${candidates[@]}"; do
    if command -v "$c" >/dev/null 2>&1; then
      command -v "$c"
      return 0
    elif [[ -f "$c" ]]; then
      printf '%s\n' "$c"
      return 0
    fi
  done
  return 1
}

if ! COMPILER="$(find_metaeditor)"; then
  echo "COMPILATION NOT EXECUTED: MetaEditor CLI not found. Set METAEDITOR_BIN to enable." >&2
  exit 3
fi

LOG_FILE="${SRC%.*}.log"
ARGS=("/compile:${SRC}" "/log:${LOG_FILE}")
if [[ -n "$INC_DIR" ]]; then
  ARGS+=("/inc:${INC_DIR}")
fi

if [[ "$COMPILER" == *.exe ]] && [[ "$(uname -s)" != MINGW* && "$(uname -s)" != CYGWIN* ]] && ! grep -qi microsoft /proc/version 2>/dev/null; then
  if command -v wine >/dev/null 2>&1; then
    wine "$COMPILER" "${ARGS[@]}" || true
  else
    echo "COMPILATION NOT EXECUTED: found $COMPILER but wine is not available." >&2
    exit 3
  fi
else
  "$COMPILER" "${ARGS[@]}" || true
fi

if [[ ! -f "$LOG_FILE" ]]; then
  echo "Compilation finished without generating log: $LOG_FILE" >&2
  exit 1
fi

# MetaEditor logs are often UTF-16LE; normalize to UTF-8 if iconv is available.
if command -v iconv >/dev/null 2>&1 && file "$LOG_FILE" 2>/dev/null | grep -qi "UTF-16"; then
  iconv -f UTF-16 -t UTF-8 "$LOG_FILE" || cat "$LOG_FILE"
else
  cat "$LOG_FILE"
fi

if grep -qiE '0 error\(s\)' "$LOG_FILE" 2>/dev/null || iconv -f UTF-16 -t UTF-8 "$LOG_FILE" 2>/dev/null | grep -qiE '0 error\(s\)'; then
  exit 0
fi

exit 1

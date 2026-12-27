#!/bin/sh
# Ultra-fast (< 2ms) passive bridge from Antigravity lifecycle hooks to GemimiPet.
PATH="/usr/bin:/bin:$PATH"
MODE="${1:-other}"
DIR="$HOME/Library/Application Support/GemimiPet"
FLAG="$DIR/agy_listening.flag"
OUT="$DIR/agy_events.jsonl"

# `dd` buffers the whole event into ONE append so parallel sessions never interleave half-written JSON lines.
if [ -f "$FLAG" ]; then
  if [ ! -f "$OUT" ] || [ "$(wc -c < "$OUT" 2>/dev/null || echo 0)" -lt 262144 ]; then
    { LC_ALL=C tr -d '\r\n'; printf '\n'; } 2>/dev/null | dd ibs=65536 obs=1048576 2>/dev/null >> "$OUT" || true
  else
    cat >/dev/null 2>&1 || true
  fi
else
  cat >/dev/null 2>&1 || true
fi

if [ "$MODE" = "stop" ]; then
  printf '{"decision":"stop"}\n'
else
  printf '{}\n'
fi

#!/bin/sh
# Ultra-fast (< 2ms) passive bridge from Antigravity lifecycle hooks to GemimiPet.
PATH="/usr/bin:/bin:$PATH"
MODE="${1:-other}"
DIR="$HOME/Library/Application Support/GemimiPet"
FLAG="$DIR/agy_listening.flag"
OUT="$DIR/agy_events.jsonl"

if [ -f "$FLAG" ]; then
  if [ ! -f "$OUT" ] || [ "$(wc -c < "$OUT" 2>/dev/null || echo 0)" -lt 262144 ]; then
    { tr -d '\r\n'; printf '\n'; } >> "$OUT" 2>/dev/null || true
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

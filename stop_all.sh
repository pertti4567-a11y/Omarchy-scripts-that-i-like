#!/usr/bin/env bash
# Stops Hotkey tools supervisor and daemons for this script directory.

set -u

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PIDFILE="${HOTKEY_PIDFILE:-/tmp/hotkey-tools-supervisor.pid}"

pids=""

# Stop supervisor first so it does not restart daemons.
if [[ -f "$PIDFILE" ]]; then
  sup="$(cat "$PIDFILE" 2>/dev/null || true)"
  if [[ -n "$sup" ]] && [[ -d "/proc/$sup" ]]; then
    pids="$pids $sup"
  fi
fi

for pid in $(pgrep -f "$DIR/.*\\.py" 2>/dev/null); do
  case "$(cat "/proc/$pid/comm" 2>/dev/null)" in
    python3*) pids="$pids $pid" ;;
  esac
done

# Deduplicate
uniq_pids=""
for pid in $pids; do
  [[ -d "/proc/$pid" ]] || continue
  case " $uniq_pids " in
    *" $pid "*) ;;
    *) uniq_pids="$uniq_pids $pid" ;;
  esac
done

if [[ -z "${uniq_pids// /}" ]]; then
  rm -f "$PIDFILE"
  echo "Ei käynnissä olevia Hotkey-prosesseja."
  exit 0
fi

echo "Pysäytetään:$uniq_pids"
kill $uniq_pids 2>/dev/null || true

for _ in 1 2 3 4 5 6 7 8 9 10; do
  alive=""
  for pid in $uniq_pids; do
    [[ -d "/proc/$pid" ]] && alive="$alive $pid"
  done
  [[ -z "${alive// /}" ]] && break
  sleep 0.2
done

for pid in $uniq_pids; do
  [[ -d "/proc/$pid" ]] && kill -9 "$pid" 2>/dev/null || true
done

rm -f "$PIDFILE"
echo "Pysäytetty."

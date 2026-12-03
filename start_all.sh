#!/usr/bin/env bash
# Supervises Hotkey tools: starts daemons, restarts them if they exit.
# Runs in foreground (suitable for systemd). Logs to $HOTKEY_LOG.

set -u

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LOG="${HOTKEY_LOG:-/tmp/hotkey-tools.log}"
PY="${HOTKEY_PY:-python3}"
PIDFILE="${HOTKEY_PIDFILE:-/tmp/hotkey-tools-supervisor.pid}"
INTERVAL="${HOTKEY_SUPERVISE_INTERVAL:-5}"
FOREGROUND=0
for arg in "$@"; do
  case "$arg" in
    --foreground) FOREGROUND=1 ;;
  esac
done
if [[ "$FOREGROUND" != "1" && -z "${INVOCATION_ID:-}" && -z "${HOTKEY_FOREGROUND:-}" ]]; then
  nohup "$0" --foreground "$@" >>"$LOG" 2>&1 &
  echo "Hotkey-työkalut käynnistetty taustalle (supervisor pid $!). Logi: $LOG"
  exit 0
fi

# Daemon scripts to supervise. CLI helpers are not daemons.
DAEMONS=(autoclicker.py dpiswitch.py forceclose.py)

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$LOG"; }

is_running_pid() {
  local pid="$1"
  [[ -n "$pid" ]] && [[ -d "/proc/$pid" ]]
}

daemon_pid() {
  local name="$1"
  pgrep -f "$PY -u $DIR/$name" 2>/dev/null | head -n1
}

start_daemon() {
  local name="$1"
  if [[ ! -f "$DIR/$name" ]]; then
    log "PUUTTUU: $DIR/$name"
    return 1
  fi
  nohup "$PY" -u "$DIR/$name" >>"$LOG" 2>&1 &
  log "käynnistetty: $name (pid $!)"
}

stop_children() {
  local pids=""
  for name in "${DAEMONS[@]}"; do
    local pid
    pid="$(daemon_pid "$name")"
    [[ -n "$pid" ]] && pids="$pids $pid"
  done
  if [[ -n "${pids// /}" ]]; then
    log "pysäytetään daemoneja:$pids"
    kill $pids 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      local alive=""
      for pid in $pids; do
        [[ -d "/proc/$pid" ]] && alive="$alive $pid"
      done
      [[ -z "${alive// /}" ]] && break
      sleep 0.2
    done
    for pid in $pids; do
      [[ -d "/proc/$pid" ]] && kill -9 "$pid" 2>/dev/null || true
    done
  fi
}

cleanup() {
  trap - INT TERM EXIT
  log "supervisor pysähtyy ($DIR)"
  stop_children
  rm -f "$PIDFILE"
  exit 0
}

# Stop existing supervisor for this DIR.
if [[ -f "$PIDFILE" ]]; then
  old="$(cat "$PIDFILE" 2>/dev/null || true)"
  if is_running_pid "$old"; then
    log "pysäytetään vanha supervisor (pid $old)"
    kill "$old" 2>/dev/null || true
    for _ in 1 2 3 4 5; do
      is_running_pid "$old" || break
      sleep 0.2
    done
    is_running_pid "$old" && kill -9 "$old" 2>/dev/null || true
  fi
  rm -f "$PIDFILE"
fi

# Also stop stale daemons started from this DIR.
for pid in $(pgrep -f "$DIR/.*\\.py" 2>/dev/null); do
  case "$(cat "/proc/$pid/comm" 2>/dev/null)" in
    python3*) kill "$pid" 2>/dev/null || true ;;
  esac
done
sleep 0.3

echo $$ > "$PIDFILE"
trap cleanup INT TERM EXIT

log "--- supervisor käynnistyy ($DIR)"
while true; do
  for name in "${DAEMONS[@]}"; do
    pid="$(daemon_pid "$name")"
    if ! is_running_pid "$pid"; then
      start_daemon "$name"
    fi
  done
  sleep "$INTERVAL" &
  wait $! || true
done

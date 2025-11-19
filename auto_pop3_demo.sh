#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
STDBUF_BIN="$(command -v stdbuf || true)"

HOST="127.0.0.1"
PORT=8110
DELAY=5
POP_USER="demo"
POP_PASS="password"
KEEP_RUNNING=1
SKIP_KILL=0

usage() {
  cat <<USAGE
Usage: $(basename "$0") [options]

Options:
  --host <addr>        Bind/target address (default 127.0.0.1)
  --port <port>        POP3 port (default 8110)
  --delay <seconds>    Seconds to wait before POP3 login (default 5)
  --user <user>        POP3 USER value (default demo)
  --pass <pass>        POP3 PASS value (default password)
  --skip-kill          Skip terminating processes already using the port
  --no-wait            Exit after POP3 demo instead of keeping server up
  -h, --help           Show this help text
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host) HOST="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --delay) DELAY="$2"; shift 2 ;;
    --user) POP_USER="$2"; shift 2 ;;
    --pass) POP_PASS="$2"; shift 2 ;;
    --skip-kill) SKIP_KILL=1; shift ;;
    --no-wait) KEEP_RUNNING=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

kill_port() {
  local port="$1"
  local pids
  if ! pids=$(lsof -ti "tcp:${port}" 2>/dev/null); then
    return
  fi
  [[ -z "$pids" ]] && return
  echo "[pop-demo] Terminating processes on port ${port}: ${pids}"
  for pid in $pids; do
    kill "$pid" 2>/dev/null || true
  done
  sleep 1
  for pid in $pids; do
    if lsof -ti "tcp:${port}" | grep -q "$pid"; then
      echo "[pop-demo] Force killing PID ${pid}"
      kill -9 "$pid" 2>/dev/null || true
    fi
  done
  sleep 1
}

wait_for_port() {
  local host="$1"
  local port="$2"
  for _ in {1..50}; do
    if nc -z "$host" "$port" 2>/dev/null; then
      return 0
    fi
    sleep 0.2
  done
  echo "[pop-demo] Timeout waiting for ${host}:${port}" >&2
  return 1
}

SERVER_PID=""

cleanup() {
  if [[ -n "$SERVER_PID" ]]; then
    echo "[pop-demo] Shutting down POP3 server (PID $SERVER_PID)..."
    kill "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

start_server() {
  echo "[pop-demo] Starting POP3 server on ${HOST}:${PORT}"
  if [[ -n "$STDBUF_BIN" ]]; then
    "$STDBUF_BIN" -oL -eL python3 "${SCRIPT_DIR}/simple_pop3_server.py" --host "$HOST" --port "$PORT" &
  else
    python3 -u "${SCRIPT_DIR}/simple_pop3_server.py" --host "$HOST" --port "$PORT" &
  fi
  SERVER_PID=$!
  wait_for_port "$HOST" "$PORT"
  echo "[pop-demo] POP3 server ready (PID $SERVER_PID)"
}

countdown() {
  local seconds="$1"
  echo "[pop-demo] Waiting ${seconds}s before POP3 login..."
  for ((remaining=seconds; remaining>0; remaining--)); do
    printf "\r[pop-demo] %ds" "$remaining"
    sleep 1
  done
  printf "\r"
}

run_pop3_demo() {
  echo "[pop-demo] Connecting to POP3 as ${POP_USER}"
  python3 - <<PY
import poplib

client = poplib.POP3("${HOST}", ${PORT}, timeout=10)
client.set_debuglevel(1)
client.user("${POP_USER}")
client.pass_("""${POP_PASS}""")
count, total = client.stat()
print(f"[pop-demo] STAT → {count} messages / {total} bytes")
resp, items, _ = client.list()
print("[pop-demo] LIST response:", resp.decode().strip())
for entry in items:
    print("[pop-demo] LIST entry:", entry.decode())
resp, lines, _ = client.retr(1)
print("[pop-demo] RETR status:", resp.decode().strip())
preview = "\\n".join(line.decode() for line in lines[:8])
print("[pop-demo] Message preview:\\n", preview)
client.quit()
PY
  echo "[pop-demo] POP3 transaction complete."
}

[[ $SKIP_KILL -eq 0 ]] && kill_port "$PORT"

start_server
countdown "$DELAY"
run_pop3_demo

if [[ $KEEP_RUNNING -eq 1 ]]; then
  echo "[pop-demo] Server will keep running for manual tests. Press Ctrl+C to stop."
  wait
else
  echo "[pop-demo] Demo finished. Stopping server."
fi


#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
STDBUF_BIN="$(command -v stdbuf || true)"

HOST="127.0.0.1"
PORT=2525
DELAY=5
SENDER="demo-sender@localhost"
RECIPIENT="demo-recipient@localhost"
KEEP_RUNNING=1
SKIP_KILL=0

usage() {
  cat <<USAGE
Usage: $(basename "$0") [options]

Options:
  --host <addr>        Bind/target address (default 127.0.0.1)
  --port <port>        SMTP port (default 2525)
  --delay <seconds>    Seconds to wait before sending mail (default 5)
  --sender <addr>      MAIL FROM value (default demo-sender@localhost)
  --recipient <addr>   RCPT TO value (default demo-recipient@localhost)
  --skip-kill          Skip terminating processes already using the port
  --no-wait            Exit after the SMTP demo instead of keeping server up
  -h, --help           Show this help text
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host) HOST="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --delay) DELAY="$2"; shift 2 ;;
    --sender) SENDER="$2"; shift 2 ;;
    --recipient) RECIPIENT="$2"; shift 2 ;;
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
  echo "[smtp-demo] Terminating processes on port ${port}: ${pids}"
  for pid in $pids; do
    kill "$pid" 2>/dev/null || true
  done
  sleep 1
  for pid in $pids; do
    if lsof -ti "tcp:${port}" | grep -q "$pid"; then
      echo "[smtp-demo] Force killing PID ${pid}"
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
  echo "[smtp-demo] Timeout waiting for ${host}:${port}" >&2
  return 1
}

SERVER_PID=""

cleanup() {
  if [[ -n "$SERVER_PID" ]]; then
    echo "[smtp-demo] Shutting down SMTP server (PID $SERVER_PID)..."
    kill "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

start_server() {
  echo "[smtp-demo] Starting SMTP server on ${HOST}:${PORT}"
  if [[ -n "$STDBUF_BIN" ]]; then
    "$STDBUF_BIN" -oL -eL python3 "${SCRIPT_DIR}/simple_mail_server.py" --host "$HOST" --port "$PORT" &
  else
    python3 -u "${SCRIPT_DIR}/simple_mail_server.py" --host "$HOST" --port "$PORT" &
  fi
  SERVER_PID=$!
  wait_for_port "$HOST" "$PORT"
  echo "[smtp-demo] SMTP server ready (PID $SERVER_PID)"
}

countdown() {
  local seconds="$1"
  echo "[smtp-demo] Waiting ${seconds}s before sending mail..."
  for ((remaining=seconds; remaining>0; remaining--)); do
    printf "\r[smtp-demo] %ds" "$remaining"
    sleep 1
  done
  printf "\r"
}

send_demo_email() {
  echo "[smtp-demo] Sending demo email from ${SENDER} to ${RECIPIENT}"
  python3 - <<PY
import smtplib
from email.message import EmailMessage

msg = EmailMessage()
msg["From"] = "${SENDER}"
msg["To"] = "${RECIPIENT}"
msg["Subject"] = "Wireshark SMTP demo"
msg.set_content(
    "Hello from auto_smtp_demo.sh!\\n\\n"
    "This message exists to produce HELO/MAIL FROM/RCPT TO/DATA frames "
    "for Wireshark practice.\\n"
)

with smtplib.SMTP("${HOST}", ${PORT}, timeout=10) as client:
    client.set_debuglevel(1)
    client.send_message(msg)
PY
  echo "[smtp-demo] SMTP transaction complete."
}

[[ $SKIP_KILL -eq 0 ]] && kill_port "$PORT"

start_server
countdown "$DELAY"
send_demo_email

if [[ $KEEP_RUNNING -eq 1 ]]; then
  echo "[smtp-demo] Server will keep running for manual tests. Press Ctrl+C to stop."
  wait
else
  echo "[smtp-demo] Demo finished. Stopping server."
fi


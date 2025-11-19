#!/usr/bin/env python3
"""
Simple SMTP-like server intended for classroom protocol demos.

The server implements a tiny subset of RFC 5321 so you can point a legacy
mail client (configured without TLS and with manual server/port override)
at it while capturing packets with Wireshark.  It only listens on localhost
by default to avoid exposing an unauthenticated relay to the network.
"""

from __future__ import annotations

import argparse
import socket
import threading
from datetime import datetime
from typing import List, Tuple

BANNER = "220 demo.local SimpleSMTPServer ready"
OK_GENERIC = "250 OK"


def _log(prefix: str, message: str) -> None:
    timestamp = datetime.now().strftime("%H:%M:%S")
    print(f"[{timestamp}] {prefix:<8} {message}")


class SimpleSMTPServer:
    """Very small SMTP subset suitable for protocol demos."""

    def __init__(self, host: str = "127.0.0.1", port: int = 2525) -> None:
        self.host = host
        self.port = port
        self._socket: socket.socket | None = None
        self._clients: List[Tuple[threading.Thread, socket.socket]] = []

    def start(self) -> None:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as srv:
            srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            srv.bind((self.host, self.port))
            srv.listen(5)
            self._socket = srv
            _log("server", f"Listening on {self.host}:{self.port}")
            try:
                while True:
                    conn, addr = srv.accept()
                    _log("accept", f"{addr[0]}:{addr[1]}")
                    thread = threading.Thread(
                        target=self._handle_client, args=(conn, addr), daemon=True
                    )
                    self._clients.append((thread, conn))
                    thread.start()
            except KeyboardInterrupt:
                _log("server", "Shutting down (Ctrl+C)")
            finally:
                for thread, conn in self._clients:
                    conn.close()
                    thread.join(timeout=0.1)

    def _handle_client(self, conn: socket.socket, addr: Tuple[str, int]) -> None:
        with conn:
            reader = conn.makefile("r", encoding="utf-8", newline="\r\n")
            # Use newline="" so we can control CRLF manually and avoid double \r\r\n sequences.
            writer = conn.makefile("w", encoding="utf-8", newline="")
            writer.write(f"{BANNER}\r\n")
            writer.flush()

            mail_from = ""
            rcpt_to: List[str] = []
            data_buffer: List[str] = []
            in_data = False

            for line in reader:
                command = line.strip()
                _log("client", f"{addr[0]} {command}")

                if in_data:
                    if command == ".":
                        in_data = False
                        writer.write("250 Message accepted for delivery\r\n")
                        writer.flush()
                        _log(
                            "email",
                            f"MAIL FROM:{mail_from} RCPT TO:{rcpt_to} "
                            f"DATA:{len(data_buffer)} lines",
                        )
                        data_buffer.clear()
                    else:
                        data_buffer.append(command)
                    continue

                upper = command.upper()
                if upper.startswith("HELO") or upper.startswith("EHLO"):
                    writer.write(f"250 Hello {command.split(maxsplit=1)[-1]}\r\n")
                elif upper.startswith("MAIL FROM"):
                    mail_from = command[10:].strip()
                    writer.write(OK_GENERIC + "\r\n")
                elif upper.startswith("RCPT TO"):
                    rcpt_to.append(command[8:].strip())
                    writer.write(OK_GENERIC + "\r\n")
                elif upper == "DATA":
                    writer.write("354 End data with <CR><LF>.<CR><LF>\r\n")
                    in_data = True
                elif upper == "RSET":
                    mail_from = ""
                    rcpt_to.clear()
                    data_buffer.clear()
                    writer.write(OK_GENERIC + "\r\n")
                elif upper == "NOOP":
                    writer.write("250 Still here\r\n")
                elif upper == "QUIT":
                    writer.write("221 Bye\r\n")
                    writer.flush()
                    break
                else:
                    writer.write("502 Command not implemented\r\n")

                writer.flush()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Run a minimal SMTP-like demo server for packet captures."
    )
    parser.add_argument("--host", default="127.0.0.1", help="Bind address (default 127.0.0.1)")
    parser.add_argument("--port", type=int, default=2525, help="TCP port to listen on")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    server = SimpleSMTPServer(host=args.host, port=args.port)
    server.start()


if __name__ == "__main__":
    main()


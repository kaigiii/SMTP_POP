#!/usr/bin/env python3
"""
Simple POP3-like server for Wireshark demos.

Provides a single mailbox with one canned message so you can record POP3
traffic without touching a real mail account. The goal is to capture USER,
PASS, STAT, LIST, RETR, QUIT in plaintext.
"""

from __future__ import annotations

import argparse
import socket
import threading
from datetime import datetime
from typing import List, Tuple

BANNER = "+OK SimplePOP3Server ready"

MESSAGE = (
    "From: demo-sender@localhost\r\n"
    "To: demo-recipient@localhost\r\n"
    "Subject: Wireshark POP3 demo\r\n"
    "\r\n"
    "This is a canned POP3 message used for packet-capture exercises.\r\n"
)


def _log(prefix: str, message: str) -> None:
    timestamp = datetime.now().strftime("%H:%M:%S")
    print(f"[{timestamp}] {prefix:<8} {message}")


class SimplePOP3Server:
    def __init__(self, host: str = "127.0.0.1", port: int = 8110) -> None:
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
            _log("server", f"POP3 listening on {self.host}:{self.port}")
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
            writer = conn.makefile("w", encoding="utf-8", newline="")
            writer.write(f"{BANNER}\r\n")
            writer.flush()

            authed = False
            deleted = False
            for line in reader:
                cmd = line.strip()
                _log("client", f"{addr[0]} {cmd}")
                upper = cmd.upper()

                if upper.startswith("USER"):
                    writer.write("+OK user accepted\r\n")
                elif upper.startswith("PASS"):
                    authed = True
                    writer.write("+OK pass accepted\r\n")
                elif upper == "STAT":
                    count = 0 if deleted else 1
                    size = len(MESSAGE.encode("utf-8")) if not deleted else 0
                    writer.write(f"+OK {count} {size}\r\n")
                elif upper == "LIST":
                    if deleted:
                        writer.write("+OK 0 messages\r\n.\r\n")
                    else:
                        size = len(MESSAGE.encode("utf-8"))
                        writer.write(f"+OK 1 messages ({size} octets)\r\n1 {size}\r\n.\r\n")
                elif upper.startswith("RETR"):
                    if deleted:
                        writer.write("-ERR no such message\r\n")
                    else:
                        size = len(MESSAGE.encode("utf-8"))
                        writer.write(f"+OK {size} octets\r\n{MESSAGE}\r\n.\r\n")
                elif upper.startswith("DELE"):
                    deleted = True
                    writer.write("+OK message deleted\r\n")
                elif upper == "RSET":
                    deleted = False
                    writer.write("+OK mailbox reset\r\n")
                elif upper == "NOOP":
                    writer.write("+OK\r\n")
                elif upper == "QUIT":
                    writer.write("+OK Bye\r\n")
                    writer.flush()
                    break
                else:
                    writer.write("-ERR command not implemented\r\n")

                writer.flush()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Run a minimal POP3 demo server.")
    parser.add_argument("--host", default="127.0.0.1", help="Bind address (default 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8110, help="Listen port (default 8110)")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    server = SimplePOP3Server(args.host, args.port)
    server.start()


if __name__ == "__main__":
    main()


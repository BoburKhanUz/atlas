#!/usr/bin/env python3
"""The codes the journey server mailed, for the device journeys (M6).

A device cannot read the computer's files, so this answers over the loopback
address what the mail outbox (MAIL_TRANSPORT=outbox) holds:

    GET /code?to=<address>  ->  {"code": "123456", "createdAt": "..."}

the newest six-digit code mailed to the address, or 404 while there is none.
Started by server.sh beside the test server; never deployed.

    mail_codes.py <outbox directory> <port>
"""

import json
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit


def newest_code(outbox, address):
    """The newest mail to address as {code, createdAt}, or None."""
    newest = None
    for path in outbox.glob("*.json"):
        try:
            mail = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue  # still being written: the next question finds it
        code = re.search(r"\b\d{6}\b", mail["text"])
        if mail["to"] != address or code is None:
            continue
        if newest is None or mail["createdAt"] > newest["createdAt"]:
            newest = {"code": code.group(), "createdAt": mail["createdAt"]}
    return newest


def main():
    outbox, port = Path(sys.argv[1]), int(sys.argv[2])

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            url = urlsplit(self.path)
            to = parse_qs(url.query).get("to")
            found = newest_code(outbox, to[0]) if url.path == "/code" and to else None
            body = json.dumps(found).encode()
            self.send_response(200 if found else 404)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *_):
            pass  # the server's own log stays readable

    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()


if __name__ == "__main__":
    main()

# A backend whose requests cost CPU, so a server with a lower CPU limit is slower.
# GET /       does WORK iterations of arithmetic and replies with the server's name.
# GET /stats  replies how many requests this server has handled.
import os
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

NAME = os.environ.get("NAME", "server")
WORK = int(os.environ.get("WORK", "200000"))

handled = 0
lock = threading.Lock()


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        global handled
        if self.path == "/stats":
            body = f"{handled}\n"
        else:
            x = 0
            for i in range(WORK):
                x += i * i
            with lock:
                handled += 1
            body = f"{NAME}\n"

        data = body.encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


port = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()

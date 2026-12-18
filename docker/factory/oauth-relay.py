import argparse
import base64
import json
import subprocess
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlsplit


CALLBACK_CLIENT = """
import base64, http.client, json, sys
connection = http.client.HTTPConnection("127.0.0.1", int(sys.argv[1]), timeout=20)
connection.request("GET", sys.stdin.read())
response = connection.getresponse()
print(json.dumps({
    "status": response.status,
    "headers": [(key, value) for key, value in response.getheaders()
                if key.lower() in ("content-type", "location", "cache-control")],
    "body": base64.b64encode(response.read()).decode("ascii"),
}))
connection.close()
"""


def main():
    parser = argparse.ArgumentParser(description="Temporary local Atlassian OAuth relay")
    parser.add_argument("ticket")
    parser.add_argument("port", type=int)
    args = parser.parse_args()
    import re

    if not re.fullmatch(r"QUIZ-[1-9][0-9]*", args.ticket):
        parser.error("ticket must be QUIZ-<positive integer>")
    if not 1024 <= args.port <= 65535:
        parser.error("port must be between 1024 and 65535")
    container = f"kv-factory-{args.ticket.lower()}-agent-1"

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *values):
            pass

        def do_GET(self):
            if urlsplit(self.path).path != "/callback":
                self.send_error(404)
                return
            try:
                result = subprocess.run(
                    ["docker", "exec", "-i", container, "python", "-c",
                     CALLBACK_CLIENT, str(args.port)],
                    input=self.path, text=True, capture_output=True,
                    timeout=30, check=True,
                )
                response = json.loads(result.stdout)
                body = base64.b64decode(response["body"], validate=True)
            except (subprocess.SubprocessError, OSError, ValueError, KeyError) as error:
                print(f"Callback forwarding failed ({type(error).__name__}); "
                      "check that authentication is still pending.", file=sys.stderr)
                self.send_error(502, "Callback forwarding failed")
                return
            self.send_response(response["status"])
            for key, value in response["headers"]:
                self.send_header(key, value)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            if 200 <= response["status"] < 400:
                self.server.completed = True

    try:
        server = HTTPServer(("127.0.0.1", args.port), Handler)
    except OSError:
        print("Cannot bind the callback port on host loopback; check for another "
              "listener or relay.", file=sys.stderr)
        return 1
    server.completed = False
    server.timeout = 1
    print(f"Relay ready on 127.0.0.1:{args.port}. Refresh the failed browser page. "
          "Callback URLs are not logged.", flush=True)
    deadline = time.monotonic() + 300
    with server:
        while not server.completed and time.monotonic() < deadline:
            server.handle_request()
    if not server.completed:
        print("OAuth relay timed out; restart authentication and use its new port.",
              file=sys.stderr)
        return 1
    print("Callback delivered. Verify authentication success in Copilot.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)

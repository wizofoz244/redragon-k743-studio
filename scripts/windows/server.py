"""Zero-dependency loopback-only HTTP server with security & no-cache headers for WebHID."""
import argparse
import functools
import http.server
import os
import socketserver
import threading
import webbrowser


class LoopbackTCPServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


class SecureNoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        super().end_headers()

    def list_directory(self, path: str):  # type: ignore[override]
        self.send_error(403, "Directory listing is disabled")
        return None


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Loopback-only static HTTP server for Redragon K743 Studio WebHID."
    )
    parser.add_argument("--port", type=int, default=8743)
    parser.add_argument("--dir", required=True)
    parser.add_argument(
        "--open",
        action="store_true",
        help="Open the bound localhost URL in the default browser.",
    )
    args = parser.parse_args()

    serve_dir = os.path.abspath(args.dir)
    if not os.path.isdir(serve_dir):
        raise SystemExit(f"Web root directory not found: {serve_dir}")

    handler = functools.partial(SecureNoCacheHandler, directory=serve_dir)
    for port in range(args.port, args.port + 11):
        try:
            with LoopbackTCPServer(("127.0.0.1", port), handler) as httpd:
                url = f"http://localhost:{port}/"
                print(f"Serving {serve_dir} at {url} (127.0.0.1 loopback, no-cache)")
                print("Press Ctrl+C to stop.")
                if args.open:
                    timer = threading.Timer(0.4, webbrowser.open, args=(url,))
                    timer.daemon = True
                    timer.start()
                try:
                    httpd.serve_forever()
                except KeyboardInterrupt:
                    print("\nShutting down local server.")
            return
        except OSError:
            continue
    raise SystemExit(f"Could not bind 127.0.0.1 on ports {args.port}..{args.port + 10}")


if __name__ == "__main__":
    main()

"""Zero-dependency local HTTP server with Cache-Control: no-store for WebHID."""
import argparse
import functools
import http.server
import socketserver


class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        super().end_headers()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8743)
    parser.add_argument("--dir", required=True)
    args = parser.parse_args()

    handler = functools.partial(NoCacheHandler, directory=args.dir)
    for port in range(args.port, args.port + 11):
        try:
            with socketserver.ThreadingTCPServer(("127.0.0.1", port), handler) as httpd:
                print(f"Serving {args.dir} at http://localhost:{port}/ (no-cache)")
                httpd.serve_forever()
            return
        except OSError:
            continue
    raise SystemExit(f"Could not bind 127.0.0.1 on ports {args.port}..{args.port + 10}")


if __name__ == "__main__":
    main()

"""Review pages (export/*.html) for this computer and for a phone on the same Wi-Fi: python tools/review_server.py [port]

Only export/ and assets/ are served, read-only: nothing else of the project (source, .git) is reachable. It listens on
127.0.0.1 and on this computer's own Wi-Fi / LAN address, not on VPN adapters (Hamachi). Parts of files (Range) are served
too: phones won't play audio without them. Pages aren't cached, so a rebuilt page shows at once. Every page gets a phone
layout and Copy buttons that work there (browsers keep the clipboard from pages on a plain network address).
"""
import http.server
import ipaddress
import os
import re
import socket
import sys
import threading

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OPEN = [os.path.join(ROOT, d) for d in ("export", "assets")]
HOME_NETS = [ipaddress.ip_network(n) for n in ("192.168.0.0/16", "10.0.0.0/8", "172.16.0.0/12")]

FOR_PHONES = b"""<meta name=viewport content="width=device-width,initial-scale=1"><script>
if(!navigator.clipboard)Object.defineProperty(navigator,"clipboard",{value:{writeText(t){const a=document.createElement("textarea");
a.value=t;a.style.cssText="position:fixed;top:0;opacity:0;font-size:16px";document.body.append(a);a.focus();a.setSelectionRange(0,t.length);
const ok=document.execCommand("copy");a.remove();return ok?Promise.resolve():Promise.reject(new Error("copy"))}}})</script>"""


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=ROOT, **k)

    def send_head(self):
        if self.path.split("?")[0] == "/":
            self.send_response(302)
            self.send_header("Location", "/export/")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        path = os.path.realpath(self.translate_path(self.path))
        if not any(path == d or path.startswith(d + os.sep) for d in OPEN):
            self.send_error(404)
            return None
        if path.lower().endswith(".html") and os.path.isfile(path):
            with open(path, "rb") as f:
                page = f.read()
            at = re.match(rb"\xef\xbb\xbf|", page).end()
            start = re.match(rb"\s*<!doctype[^>]*>", page[at:], re.I)
            at += start.end() if start else 0
            page = page[:at] + FOR_PHONES + page[at:]
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(page)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(page)
            return None
        part = re.fullmatch(r"bytes=(\d*)-(\d*)", self.headers.get("Range", ""))
        if not part or part.group(0) == "bytes=-" or not os.path.isfile(path):
            return super().send_head()
        size = os.path.getsize(path)
        a, b = part.groups()
        first = int(a) if a else max(0, size - int(b))
        last = min(int(b), size - 1) if a and b else size - 1
        if first > last:
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{size}")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        with open(path, "rb") as f:
            f.seek(first)
            data = f.read(last - first + 1)
        self.send_response(206)
        self.send_header("Content-Type", self.guess_type(path))
        self.send_header("Content-Range", f"bytes {first}-{last}/{size}")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)
        return None

    def end_headers(self):
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


def home_address():
    """This computer's address on the home network (None if there is none)."""
    found = []
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        try:
            s.connect(("192.0.2.1", 9))   # (nothing is sent: it only picks the way out)
            found.append(s.getsockname()[0])
        except OSError:
            pass
    found += socket.gethostbyname_ex(socket.gethostname())[2]
    for net in HOME_NETS:
        for a in found:
            if ipaddress.ip_address(a) in net:
                return a
    return None


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    here = http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler)
    lan = home_address()
    if lan:
        try:
            wifi = http.server.ThreadingHTTPServer((lan, port), Handler)
            threading.Thread(target=wifi.serve_forever, daemon=True).start()
            print(f"phone: http://{lan}:{port}/export/", flush=True)
        except OSError as e:
            print(f"no phone address: {e}", flush=True)
    print(f"here:  http://localhost:{port}/export/", flush=True)
    here.serve_forever()

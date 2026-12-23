#!/usr/bin/env python3
"""The little web that test_app.cpp browses: plain http on argv[1], the same behind a certificate nobody trusts on argv[2]."""
import faulthandler, http.server, json, os, socketserver, ssl, subprocess, sys, tempfile, threading

faulthandler.dump_traceback_later(12)   # says where it is stuck, should it not be ready by then

LOG = []
STYLE = "<style>body{margin:0;font:18px/1.6 system-ui,sans-serif;background:%s;color:%s}main{max-width:44rem;margin:0 auto;padding:9vh 2rem}h1{font-size:3rem;line-height:1.1;font-weight:600}a{color:inherit}</style>"
LOOKS = {"/": ("#f4efe6", "#1d2b2a"), "/two": ("#123c3a", "#e9f3ee"), "/three": ("#d9573b", "#fff4ec"), "/four": ("#20242e", "#cfd6e6"), "/five": ("#e8c547", "#2b2410"), "/six": ("#f7f7f5", "#222")}
PARA = "The committee met on Tuesday, and after a long debate it agreed, by a narrow vote, to publish the report in full. "

def page(path):
    bg, fg = LOOKS[path]
    names = {"/": "Harbour notes", "/two": "A field guide to moss", "/three": "Kiln diary", "/four": "Night trains", "/five": "Sunday market", "/six": "Plain page"}
    links = " ".join('<a id="l%s" href="%s">%s</a>' % (p.strip("/") or "home", p, n) for p, n in names.items() if p != path)
    return ("<!doctype html><title>%s</title>" % names[path]) + STYLE % (bg, fg) + (
        '<main><h1>%s</h1><article>%s</article>' % (names[path], "".join("<p>%s</p>" % (PARA * 2) for _ in range(3))) +
        '<div class="promo" id="promo">Buy a thing today</div><p>%s</p>' % links +
        '<p><a id="mail" href="mailto:a@b.c">write</a> <a id="js" href="javascript:window.ran=1">code</a> <a id="pop" target="_blank" href="/five">new</a> <a id="file" href="/file">file</a></p>'
        '<input id="box"></main>'
        '<script>document.cookie="fromjs=1;max-age=9999";try{localStorage.setItem("k","v")}catch(e){window.storeThrew=1}</script>'
        '<script src="http://securepubads.g.doubleclick.net/gpt.js"></script>')

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        path = self.path.split("?")[0]
        LOG.append({"path": self.path, "host": self.headers.get("Host"), "cookie": self.headers.get("Cookie"), "gpc": self.headers.get("Sec-GPC"), "ua": self.headers.get("User-Agent")})
        kind, extra = "text/html; charset=utf-8", []
        if path in LOOKS: body = page(path); extra = [("Set-Cookie", "fromserver=1; Max-Age=9999; Path=/")]
        elif path == "/log": body, kind = json.dumps(LOG), "application/json"
        elif path == "/gpt.js": body, kind = "window.adRan=1", "text/javascript"
        elif path == "/file": body, kind = "x" * 5000, "application/octet-stream"; extra = [("Content-Disposition", 'attachment; filename="../re\u202eport.bin"'.encode("utf-8").decode("latin-1"))]
        elif path == "/popup": body = "<title>Popup</title><script>window.open('/five')</script>quiet"
        elif path == "/ask": body = "<title>Ask</title><script>setTimeout(function(){window.said=confirm('Delete it all?')},200)</script>"
        elif path == "/banner": body = "<title>Banner</title><style>body{overflow:hidden}</style><div id='onetrust-banner-sdk'><button id='onetrust-accept-btn-handler' onclick=\"window.said='yes'\">Accept</button><button id='onetrust-reject-all-handler' onclick=\"window.said='no'\">Reject</button></div>"
        else:
            self.send_error(404); return
        data = body.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        for k, v in extra: self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

class Server(http.server.ThreadingHTTPServer):
    def server_bind(self):
        # Python's own also looks up this computer's name, which takes a Mac without one many seconds.
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = "localhost", self.server_address[1]
    def handle_error(self, request, client_address):
        # A browser that is closed, or gives up on a page, drops its connections. That is not an error here.
        if not isinstance(sys.exc_info()[1], ConnectionError): super().handle_error(request, client_address)

plain = Server(("127.0.0.1", int(sys.argv[1])), Handler)
threading.Thread(target=plain.serve_forever, daemon=True).start()
tls = Server(("127.0.0.1", int(sys.argv[2])), Handler)
d = tempfile.mkdtemp()
subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", d + "/k", "-out", d + "/c", "-days", "2", "-subj", "/CN=nobody.test"], check=True, stderr=subprocess.DEVNULL)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(d + "/c", d + "/k")
tls.socket = ctx.wrap_socket(tls.socket, server_side=True)
faulthandler.cancel_dump_traceback_later()
print("ready", flush=True)
tls.serve_forever()

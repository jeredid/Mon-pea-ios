# Faux NAS pour les captures : données inventées, jamais celles du vrai NAS
import json, math, time, urllib.parse
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
now = time.time(); day = lambda n: time.strftime("%Y-%m-%d", time.gmtime(now - n * 86400))
A = [("CW8.PA", "Amundi MSCI World UCITS ETF", 22, 480, 571.2), ("ESE.PA", "BNP Paribas Easy S&P 500 UCITS ETF", 160, 24.1, 28.7),
     ("PAEEM.PA", "Amundi PEA Emergent UCITS ETF", 60, 21.5, 24.9), ("ENGI.PA", "Engie SA", 60, 16.2, 15.4)]
STATE = {"assets": [{"id": t, "type": "etf", "env": "PEA", "ticker": t, "name": n, "qty": q, "buy": b, "price": p, "prev": p / 1.008, "tx": [{"d": day(400), "q": q, "p": b}]} for t, n, q, b, p in A],
         "history": [], "pea": {"cash": 214.5}, "fin": {"at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)), "n": 0}}
R = {"1d": 1, "1mo": 30, "6mo": 182, "ytd": 200, "1y": 365, "5y": 1826, "max": 2500}
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}; ct = "application/json"
        if u.path == "/api/state": o = STATE
        elif u.path == "/api/quotes": o = {t: {"price": p, "prev": p / 1.008, "currency": "EUR"} for t, _, _, _, p in A}
        elif u.path == "/api/history":
            p = next(x[4] for x in A if x[0] == q["s"]); d = R[q["range"]]; n = 100
            o = {"t": [int(now - d * 86400 * (1 - i / n)) for i in range(n + 1)], "c": [p * (1 - .0006 * d * (1 - i / n)) * (1 + .008 * math.sin(i / 6 + len(q["s"]))) for i in range(n + 1)] if d < 1000 else [p * (.5 + .5 * i / n) for i in range(n + 1)]}
        else:
            ct = "text/html; charset=utf-8"
            o = "<!doctype html><meta name=viewport content='width=device-width,viewport-fit=cover'><body style='background:#ccd8ff;font:600 28px system-ui'><nav>BARRE WEB</nav><p id=x></p><script>let curT='home';function closeAsset(){}function showTab(t){curT=t;x.textContent='Page web : '+t}</script>"
        b = o.encode() if isinstance(o, str) else json.dumps(o).encode()
        self.send_response(200); self.send_header("Content-Type", ct); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
ThreadingHTTPServer(("127.0.0.1", 8099), H).serve_forever()

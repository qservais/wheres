#!/usr/bin/env python3
"""Faux site local pour voir l'aller-retour du tampon natif sans rien écrire en production.

    python3 mobile/ios/tests/faux-site.py 8765 [scenario]
    xcrun simctl launch <udid> coffee.wheres.app -WCStampBase http://127.0.0.1:8765

Réponses calquées sur le contrat réel (src/pages/api/visits.ts, likes.ts, favorites.ts). Le scénario se change en cours de route en
écrivant un mot dans le fichier `scenario` à côté de ce script : membre (défaut), invite, loin, panne, muet (aucune réponse).
Une seule visite par café et par jour, comme le serveur : un second envoi ne rapporte rien.
"""
import json, sys, time, pathlib, urllib.parse
from http.server import BaseHTTPRequestHandler, HTTPServer

HERE = pathlib.Path(__file__).parent
seen = {}  # (cafeId, jour) -> confirmation


def scenario():
    f = HERE / "scenario"
    return f.read_text().strip() if f.exists() else (sys.argv[2] if len(sys.argv) > 2 else "membre")


class Site(BaseHTTPRequestHandler):
    def reply(self, status, body):
        data = json.dumps(body).encode() if not isinstance(body, bytes) else body
        self.send_response(status)
        self.send_header("content-type", "application/json" if not isinstance(body, bytes) else "text/html")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        url = urllib.parse.urlparse(self.path)
        ids = urllib.parse.parse_qs(url.query).get("ids", [""])[0].split(",")
        if url.path == "/api/likes/":
            return self.reply(200, {"counts": {i: 5 for i in ids}, "liked": []})
        if url.path == "/api/favorites/":
            return self.reply(200, {"signedIn": scenario() != "invite", "favorites": []})
        self.reply(404, b"<!doctype html><title>404</title>")

    def do_POST(self):
        form = dict(urllib.parse.parse_qsl(self.rfile.read(int(self.headers.get("content-length", 0))).decode(), keep_blank_values=True))
        s = scenario()
        print("POST", self.path, s, {k: ("…" if k in ("lat", "lon") and v else v) for k, v in form.items()}, flush=True)  # jamais la position
        if self.path != "/api/visits/":
            return self.reply(404, b"<!doctype html><title>404</title>")
        if s == "muet":
            time.sleep(12)  # au-delà du délai de l'app : comme hors ligne
            return
        if s == "panne":
            return self.reply(503, b"<!doctype html><title>503</title>")
        if s == "invite":
            return self.reply(401, b"Connexion requise")
        time.sleep(0.4)
        day, cafe = form.get("visitedOn", ""), form.get("cafeId", "")
        located = form.get("mode") == "onsite" and form.get("lat")
        confirmed = bool(located) and s != "loin"
        status = "confirmed" if confirmed else "far" if located else "declared"
        first = (cafe, day) not in seen
        already = seen.get((cafe, day)) == "confirmed"
        seen[(cafe, day)] = "confirmed" if confirmed or already else "declared"
        lines = []
        if first and confirmed:
            lines = [{"label": "Nouveau café confirmé sur place", "amount": 30}, {"label": "Sticker First Sip", "amount": 50}, {"label": "Sticker Premier tampon", "amount": 50}]
        elif first:
            lines = [{"label": "Visite notée", "amount": 5}]
        elif confirmed and not already:
            lines = [{"label": "Présence confirmée sur place", "amount": 25}]
        now = int(time.time() * 1000)
        total = sum(l["amount"] for l in lines)
        self.reply(200, {
            "visit": {"id": "01DEMOVISITE", "cafeId": cafe, "visitedOn": day, "confirmation": "confirmed" if confirmed or already else "declared", "confirmedAt": now if confirmed else None},
            "back": False, "newBadges": ["first-sip", "premier-tampon"] if first and confirmed else [], "woffees": total, "confirmed": confirmed, "secrets": 0,
            "ticket": {"status": status, "from": now - 400, "to": now, "lines": lines, "total": total, "back": False,
                       "context": ["Ton 1er café à Liège, nouvelle ville au passeport."] if first else [], "week": [], "quest": None, "next": None, "review": 20,
                       "visitsHere": 1, "visit": {"id": "01DEMOVISITE", "drink": None}},
        })

    def log_message(self, *a):
        pass


HTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8765), Site).serve_forever()

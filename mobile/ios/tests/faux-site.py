#!/usr/bin/env python3
"""Faux site local pour voir l'aller-retour du tampon natif sans rien écrire en production.

    python3 mobile/ios/tests/faux-site.py 8765 [scenario]
    xcrun simctl launch <udid> coffee.wheres.app -WCStampBase http://127.0.0.1:8765

Réponses calquées sur le contrat réel (src/pages/api/visits.ts, src/domain/collection.ts, likes.ts, favorites.ts). Le scénario se change
en cours de route en écrivant un mot dans le fichier `scenario` à côté de ce script : membre (défaut), invite, loin, panne, muet (aucune
réponse, mais la visite est enregistrée : une réponse perdue), retour (les 2 h de « Rebonjour ! » sont tenues pour écoulées),
indispo (connecté, mais bons, avis et journal répondent 503), neuf (connecté, aucun passage), favoris (les cœurs répondent, les favoris
503 : on ne sait pas qui regarde), lent (chaque lecture attend 4 s), sourd (aucune lecture ne répond),
sansphoto (la photo du journal manque). Membres, bons, avis et passages sont inventés.
Comme le serveur : une visite par café et par jour, un doublon fusionne et garde la confirmation et l'heure du premier tampon ; une
position ne compte que pour le jour même (`past` sinon) ; `visitedOn` vide vaut aujourd'hui.
"""
import json, sys, time, pathlib, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = pathlib.Path(__file__).parent
seen = {}  # (cafeId, jour) -> {"c": confirmation, "at": heure du premier tampon confirmé}
won_back = set()
toggled = set()


def scenario():
    f = HERE / "scenario"
    return f.read_text().strip() if f.exists() else (sys.argv[2] if len(sys.argv) > 2 else "membre")


LAST = "2027-01-24"
DRINKS = ["Flat white", "Café filtre", "Flat white", None, "Cappuccino"]


def passages(cafe):
    """Trente-quatre passages fictifs, en deux tranches : dates, statuts, notes et photos de toutes les sortes."""
    out = []
    for i in range(34):
        day = time.strftime("%Y-%m-%d", time.localtime(time.time() - (2 + i * 9) * 86400))
        status = "souvenir" if i > 31 else "declared" if i % 4 == 2 else "confirmed"
        out.append({"id": f"01DEMO{i:02d}", "day": None if i == 33 else day[:7] if i == 32 else day, "status": status, "drink": DRINKS[i % 5],
                    "cafe": {"id": cafe}, "note": "En terrasse, avec un livre. La table du fond est la bonne." if i == 0 else None,
                    "photo": "/api/visits/01DEMO01/photo/" if i == 1 else None})
    return out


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
        print("GET", url.path, scenario(), flush=True)
        before = dict(seen)  # une réponse lente dit l'état d'avant l'attente
        if scenario() == "lent":
            time.sleep(4)
        if scenario() == "sourd":
            return time.sleep(25)  # au-delà du délai de l'app
        if url.path == "/api/favorites/" and scenario() == "favoris":
            return self.reply(503, {"error": "indisponible"})
        if url.path == "/api/likes/":
            return self.reply(200, {"counts": {i: 5 + (("/api/likes/", i) in toggled) for i in ids}, "liked": [i for i in ids if ("/api/likes/", i) in toggled]})
        if url.path == "/api/favorites/":
            return self.reply(200, {"signedIn": scenario() != "invite", "favorites": [i for i in ids if ("/api/favorites/", i) in toggled]})
        cafe = urllib.parse.parse_qs(url.query).get("cafeId", [""])[0]
        if url.path in ("/api/me/bons/", "/api/reviews/", "/api/me/journal/") and scenario() == "indispo":
            return self.reply(503, {"error": "indisponible"})
        if url.path == "/api/me/bons/":
            bon = {"id": "01DEMOBON", "offerId": "01DEMO", "title": "Un filtre offert", "state": "active", "counter": False, "lastDay": LAST,
                   "cafe": {"id": cafe}, "url": "/fr/passport/portefeuille/#bon-01DEMOBON"}
            return self.reply(200, {"signedIn": True, "count": 1, "bon": bon} if scenario() != "invite" else {"signedIn": False})
        if url.path == "/api/reviews/":  # le troisième avis de la fiche de test vient d'un auteur bloqué : il manque ici
            return self.reply(200, {"reviews": [{"id": i} for i in ("01AVISA", "01AVISB", "01AVISD", "01AVISE")], "tags": [], "mine": None})
        if url.path == "/api/me/journal/":
            if scenario() == "invite":
                return self.reply(200, {"signedIn": False})
            after = urllib.parse.parse_qs(url.query).get("apres", [""])[0]
            if after not in ("", "suite+1"):
                return self.reply(400, {"error": "apres invalide"})
            every = passages(cafe) if scenario() != "neuf" else []
            today = before.get((cafe, time.strftime("%Y-%m-%d")))
            if today:  # le tampon du jour entre au journal
                every.insert(0, {"id": "01DEMOVISITE", "day": time.strftime("%Y-%m-%d"), "status": today["c"], "drink": None, "cafe": {"id": cafe}, "note": None, "photo": None})
            return self.reply(200, {"signedIn": True, "total": len(every), "passages": every[30:] if after else every[:30], "next": None if after or len(every) < 31 else "suite+1"})
        if url.path.startswith("/api/visits/") and url.path.endswith("/photo/"):
            f = HERE / "photo.jpg"
            return self.reply(200, f.read_bytes()) if f.exists() and scenario() != "sansphoto" else self.reply(404, b"")
        if url.path == "/api/visits/" and cafe:
            if scenario() == "invite":
                return self.reply(200, {"signedIn": False, "today": None, "visits": 0})
            v = seen.get((cafe, time.strftime("%Y-%m-%d")))
            return self.reply(200, {"signedIn": True, "today": v and {"id": "01DEMOVISITE", "confirmation": v["c"], "confirmedAt": v["at"]},
                                    "visits": sum(1 for c, _ in seen if c == cafe)})
        self.reply(404, b"<!doctype html><title>404</title>")

    def do_POST(self):
        form = dict(urllib.parse.parse_qsl(self.rfile.read(int(self.headers.get("content-length", 0))).decode(), keep_blank_values=True))
        s = scenario()
        print("POST", self.path, s, {k: ("…" if k in ("lat", "lon") and v else v) for k, v in form.items()}, flush=True)  # jamais la position
        if self.path in ("/api/likes/", "/api/favorites/") and s == "panne":
            return self.reply(503, {"error": "indisponible"})
        if self.path in ("/api/likes/", "/api/favorites/"):  # bascules : l'état vit ici, rien ne part vers le vrai site
            on = toggled.symmetric_difference_update({(self.path, form.get("cafeId"))}) or (self.path, form.get("cafeId")) in toggled
            return self.reply(200, {"liked": on, "count": 5 + on} if self.path == "/api/likes/" else {"favorite": on})
        if self.path != "/api/visits/":
            return self.reply(404, b"<!doctype html><title>404</title>")
        if s == "panne":
            return self.reply(503, b"<!doctype html><title>503</title>")
        if s == "invite":
            return self.reply(401, b"Connexion requise")
        time.sleep(0.4)
        now, today, cafe = int(time.time() * 1000), time.strftime("%Y-%m-%d"), form.get("cafeId", "")
        day = form.get("visitedOn") or today
        read = bool(form.get("lat"))
        position = read and day == today  # la position d'aujourd'hui ne prouve rien pour une autre date
        here = "confirmed" if position and s != "loin" else "declared"
        was = seen.get((cafe, day))
        back = here == "confirmed" and bool(was) and was["c"] == "confirmed" and (s == "retour" or now - was["at"] >= 2 * 3600 * 1000)
        v = seen[(cafe, day)] = {"c": "confirmed" if was and was["c"] == "confirmed" else here, "at": (was and was["at"]) or (now if here == "confirmed" else None)}
        confirmed = v["c"] == "confirmed"
        status = "confirmed" if confirmed else "past" if read and not position else "far" if position else "declared"
        sticker = back and cafe not in won_back
        if sticker:
            won_back.add(cafe)
        lines, badges = [], []
        if sticker:
            lines, badges = [{"label": "Sticker Rebonjour !", "amount": 50}], ["rebonjour"]
        elif not was and confirmed:
            lines = [{"label": "Nouveau café confirmé sur place", "amount": 30}, {"label": "Sticker First Sip", "amount": 50}, {"label": "Sticker Premier tampon", "amount": 50}]
            badges = ["first-sip", "premier-tampon"]
        elif not was:
            lines = [{"label": "Visite notée", "amount": 5}]
        elif here == "confirmed" and was["c"] != "confirmed":
            lines = [{"label": "Présence confirmée sur place", "amount": 25}]
        total = sum(l["amount"] for l in lines)
        if s == "muet":
            time.sleep(25)  # enregistrée, mais la réponse n'arrive pas : au-delà du délai de l'app
            return
        self.reply(200, {
            "visit": {"id": "01DEMOVISITE", "cafeId": cafe, "visitedOn": day, "confirmation": v["c"], "confirmedAt": v["at"]},
            "back": back, "newBadges": badges, "woffees": total, "confirmed": confirmed, "secrets": 0,
            "ticket": {"status": status, "from": now - 400, "to": now, "lines": lines, "total": total, "back": sticker,
                       "context": [] if was or sticker else ["Ton 1er café à Liège, nouvelle ville au passeport."], "week": [], "quest": None, "next": None, "review": 20,
                       "visitsHere": sum(1 for c, _ in seen if c == cafe), "visit": {"id": "01DEMOVISITE", "drink": None}},
        })

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8765), Site).serve_forever()

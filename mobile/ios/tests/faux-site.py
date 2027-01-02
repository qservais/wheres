#!/usr/bin/env python3
"""Faux site local pour voir l'aller-retour du tampon natif sans rien écrire en production.

    python3 mobile/ios/tests/faux-site.py 8765 [scenario]
    xcrun simctl launch <udid> coffee.wheres.app -WCStampBase http://127.0.0.1:8765

Réponses calquées sur le contrat réel (src/pages/api/visits.ts, src/domain/collection.ts, likes.ts, favorites.ts). Le scénario se change
en cours de route en écrivant un mot dans le fichier `scenario` à côté de ce script : membre (défaut), invite, loin, panne, muet (aucune
réponse, mais la visite est enregistrée : une réponse perdue), retour (les 2 h de « Rebonjour ! » sont tenues pour écoulées),
indispo (connecté, mais bons, avis et journal répondent 503), neuf (connecté, aucun passage), favoris (les cœurs répondent, les favoris
503 : on ne sait pas qui regarde), lent (chaque lecture attend 4 s), sourd (aucune lecture ne répond),
ancien (le tampon répond sans `stickers`, comme le site d'avant), quete, avis, ailleurs (la suite du ticket : la quête seule, l'avis seul, un lien sans écran dans l'app), vieux (connexion de plus d'un jour), limite (connexion : 429 par IP),
sansphoto (la photo du journal manque), copains (des amis ont un tampon dans ce café : une ligne au bas de l'aplat du journal de la fiche), copainsneuf (les mêmes amis, aucun passage à soi), avec --vraies-photos : actif, unseul, villefinie, pleine, villes, horsligne (faux_reel.py), gerant (membre, gérant et administrateur). Ceux du Passeport : faux_passeport.py ; de l'écriture : faux_ecrire.py ; de la Boutique et de ses bons : faux_boutique.py ; des membres, du gérant et de la Gestion : faux_club.py.
Moi et ses écrans (/api/me/, friends, contributions, woffees, settings, favorites) et leurs gestes répondent aussi ; l'état vit le temps du script. Membres, bons, avis et passages sont inventés.
Comme le serveur : une visite par café et par jour, un doublon fusionne et garde la confirmation et l'heure du premier tampon ; une
position ne compte que pour le jour même (`past` sinon) ; `visitedOn` vide vaut aujourd'hui.
"""
import json, math, sys, time, pathlib, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
sys.dont_write_bytecode = True

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import faux_accueil, faux_club, faux_ecrire, faux_passeport  # noqa: E402
from faux_boutique import Boutique  # noqa: E402
from faux_reel import Reel  # noqa: E402

reel = Reel.ask(sys.argv)  # `--vraies-photos` : les vrais cafés du guide public (faux_reel.py) ; sans lui, None et rien ne change

HERE = pathlib.Path(__file__).parent
seen = {}  # (cafeId, jour) -> {"c": confirmation, "at": heure du premier tampon confirmé}
won_back = set()
def gains(ids):
    """Comme newStickersView (src/domain/me.ts) : les mêmes que newBadges, nommés et dessinés. Un inconnu du Passeport n'a pas de dessin."""
    known = {x["id"]: x for x in (reel.held() if reel else faux_passeport.STICKERS)}
    return [{**known.get(i, {"id": i, "name": "Rebonjour !", "description": "Revenu le même jour.", "family": "habitudes", "art": None}), "seen": True} for i in ids]


boutique = Boutique(faux_passeport.state)  # un seul solde
if reel:
    reel.dress(boutique)
toggled = set()


# Le compte (App/Account/) : ce que les gestes de l'app en ont fait. Changer de scénario l'oublie.
account = {"in": None, "since": None, "under": None}
mails = {}  # adresse -> [demandes, heure de la première] : cinq e-mails de connexion par heure, codes et liens ensemble (src/auth/auth.ts)


def mail_wait(email):
    """Secondes à attendre, 0 si l'e-mail part. « plein@… » a déjà reçu les siens, il y a 18 minutes."""
    now = time.time()
    if email not in mails or now - mails[email][1] >= 3600:
        mails[email] = [5, now - 18 * 60] if email.startswith("plein@") else [0, now]
    mails[email][0] += 1
    return 0 if mails[email][0] <= 5 else max(1, math.ceil(mails[email][1] + 3600 - now))


def scenario():
    f = HERE / "scenario"
    s = f.read_text().strip() if f.exists() and not (reel and reel.no_file) else (sys.argv[2] if len(sys.argv) > 2 else "membre")
    if account["under"] != s:
        account.update({"in": None, "since": None, "under": s})
    if account["in"] is False:
        return "invite"
    return "membre" if account["in"] and s == "invite" else s


def account_act(path, body, s):
    """Better Auth, POST /api/me/settings/ et POST /api/account/delete/ : (statut, corps, en-têtes). Codes : 000000 faux, 111111 périmé, 222222 trop d'essais."""
    if path == "/api/auth/sign-out":
        account["in"] = False
        return 200, {"success": True}
    if path.startswith("/api/auth/"):
        if s == "panne":
            return 503, {}
        if s == "limite":
            return 429, {"message": "Too many requests."}, {"X-Retry-After": "40"}
        if path.endswith(("send-verification-otp", "sign-in/magic-link")):
            wait = mail_wait(json.loads(body or "{}").get("email", "").strip().lower())
            if wait:
                m = math.ceil(wait / 60)
                return 429, {"code": "TOO_MANY_MAILS", "message": f"Trop de demandes pour cette adresse. Réessaie dans {m}\u00a0minute{'s' if m > 1 else ''}."}, {"Retry-After": str(wait)}
            return 200, {"success": True}
        sent = json.loads(body or "{}")
        wrong = {"000000": (400, {"code": "INVALID_OTP"}), "111111": (400, {"code": "OTP_EXPIRED"}), "222222": (403, {"code": "TOO_MANY_ATTEMPTS"})}.get(sent.get("otp"))
        if wrong:
            return wrong
        account.update({"in": True, "since": int(time.time() * 1000)})
        return ("muet" if s == "muet" else 200), {"token": "INVENTE"}
    if s in ("panne", "invite"):
        return (503, {"error": "indisponible"}) if s == "panne" else (401, {"error": "connexion"})
    if path == "/api/account/delete/":
        if s == "vieux" and not account["since"]:
            return 403, {"error": "confirmer", "message": "Reconnecte-toi pour confirmer."}
        if json.loads(body or "{}").get("who", "01ESSAI0") != "01ESSAI0":
            return 409, {"error": "autre_compte"}
        account["in"] = False
        return ("muet" if s == "muet" else 200), {"deleted": True}
    form, r = dict(urllib.parse.parse_qsl(body, keep_blank_values=True)), settings
    handle = form.get("handle", r["handle"] or "")
    if handle == "pris":
        return 409, {"error": "Ce pseudo est déjà pris."}
    asked = {k: form.get(k, "on" if r[k] else "off") == "on" for k in ("profilePublic", "rankingOptIn", "friendsHideVisits", "emailRecap", "visitQuestions")}
    if not handle and (asked["profilePublic"] or asked["rankingOptIn"]):
        return 422, {"error": "Choisis un pseudo pour rendre ton profil public ou apparaître au classement."}
    r.update(handle=handle or None, publicName=form.get("publicName", r["publicName"] or "") or None, lang=form.get("lang", r["lang"]), **asked)
    r["device"].update({k: form[k] == "on" for k in ("dhab", "manies", "pres") if k in form})
    if "since" in form:
        r["device"]["dhabSince"] = time.strftime("%Y-%m-%d") if form["since"] == "zero" else None
    r["blocked"] = [b for b in r["blocked"] if b["id"] != form.get("unblock")]
    return ("muet" if s == "muet" else 200), {"signedIn": True, **r}


def ago(days):
    return time.strftime("%Y-%m-%d", time.localtime(time.time() - days * 86400))


# Moi, tout inventé. « À visiter » s'écrit avec les cafés d'un guide fictif ; le dernier n'y est plus.
SAVED = [("01ESSAI02", "chez-personne", "Chez Personne"), ("01ESSAI00", "cafe-exemple", "Café Exemple"), ("01ESSAI04", "le-cafe-invente", "Le Café Inventé"), ("01ESSAI99", "cafe-disparu", "Café Disparu")]
toggled.update(("/api/favorites/", i) for i, _, _ in SAVED)
incoming = [{"id": "01DEMANDE", "name": "max-fictif", "url": None}]
outgoing = [{"id": "01ENVOYEE", "name": "ines-fictive"}]
friends = [{"id": "01AMI", "name": "noe-fictif", "url": "/fr/membres/noe-fictif/", "cafes": 4, "last": [{"name": "Café Exemple", "url": "/fr/belgique/liege/cafe-exemple/", "week": "cette semaine"}, {"name": "Chez Personne", "url": "/fr/belgique/liege/chez-personne/", "week": "la semaine dernière"}]},
           {"id": "01AMIE", "name": "zoe-fictive", "url": None, "cafes": None, "last": []}]
proposals = [
    {"id": "01PROPO1", "day": ago(2), "name": "Brûlerie Imaginaire", "url": None, "kind": "new_place", "kindLabel": "Nouveau café", "status": "pending", "statusLabel": "En attente", "message": None, "canWithdraw": True},
    {"id": "01PROPO2", "day": ago(6), "name": "Café Exemple", "url": "/fr/belgique/liege/cafe-exemple/", "kind": "hours", "kindLabel": "Horaires", "status": "accepted", "statusLabel": "Acceptée", "message": {"title": "Ta correction est en ligne.", "body": "Merci, les horaires sont à jour."}, "canWithdraw": False},
    {"id": "01PROPO3", "day": ago(60), "name": "Bar Hypothétique", "url": None, "kind": "new_place", "kindLabel": "Nouveau café", "status": "refused", "statusLabel": "Pas retenue", "message": {"title": "On ne l’ajoute pas au guide.", "body": "Le café n’y est pas au centre de la proposition."}, "canWithdraw": False}]

faux_ecrire.proposals = proposals

settings = {"email": "essai@example.test", "handle": "essai-fictif", "publicName": "Essai", "lang": "fr", "profileUrl": None, "profilePublic": True, "rankingOptIn": True, "friendsHideVisits": False, "emailRecap": True, "visitQuestions": True,
            "device": {"dhab": True, "dhabSince": None, "manies": True, "pres": False}, "blocked": [{"id": "01BLOQUE", "name": "Membre", "since": "2026-12-01"}]}


def me_route(name, s):
    """Les lectures de Moi (docs/api-mobile.md). « neuf » : un compte sans rien."""
    new = s == "neuf"
    if name == "":
        saved = [i for i, _, _ in SAVED if ("/api/favorites/", i) in toggled]
        return {"name": "Essai" if new else "@essai-fictif", "initial": "C", "image": None, "woffees": 0 if new else faux_passeport.state["woffees"], "profileUrl": None if new or s in ("prive", "horscourse") else "/fr/membres/essai-fictif/", "manager": s in ("gerant", "vieux", "concurrent", "attend"), "admin": s in ("gerant", "vieux"),
                "counts": {"passages": 0, "cafes": 0, "stickers": 0, "toVisit": 0 if new else len(saved), "friendRequests": 0 if new else len(incoming), "gestion": 3 if s == "gerant" else 0}}
    if name == "friends":
        board = [] if new or not friends else [{"rank": 1, "name": "noe-fictif", "cafes": 4, "me": False}, {"rank": 2, "name": "essai-fictif", "cafes": 3, "me": True}]
        return {"handle": None if new else "essai-fictif", "shareUrl": None if new else "/fr/membres/essai-fictif/", "hidesVisits": False,
                "sees": "Une fois amis, chacun voit les cafés où l’autre a un tampon, la semaine de ses derniers tampons et sa place au classement du mois entre amis\u00a0: jamais ses visites notées, ses notes, ses photos ni l’heure.",
                "incoming": [] if new else incoming, "outgoing": [] if new else outgoing, "friends": [] if new else friends, "board": board}
    if name == "contributions":
        return {"contributions": [] if new else proposals}
    if name == "woffees":
        kinds = [("Visite chez Café Exemple", 30), ("Sticker First Sip", 50), ("Un filtre offert", -130), ("Visite notée", 5)]
        lines, balance = [], faux_passeport.state["woffees"]
        for i in range(0 if new else 60):
            label, amount = kinds[i % 4]
            lines.append({"day": ago(1 + i * 7), "label": label, "amount": amount, "balance": balance})
            balance -= amount
        return {"woffees": 0 if new else faux_passeport.state["woffees"], "entries": lines}
    if name == "settings":
        return {**settings, **({"handle": None, "publicName": None, "profilePublic": False, "rankingOptIn": False, "blocked": []} if new else {"profilePublic": False, "rankingOptIn": s == "prive"} if s in ("prive", "horscourse") else {})}
    if name == "favorites":
        return {"toVisit": [] if new else [{"id": i, "slug": g, "name": n, "citySlug": "liege", "cityName": "Liège", "countrySlug": "belgique", "address": "Rue de l’Exemple 1", "cafeStatus": "closed" if g == "cafe-disparu" else "published", "status": "saved"} for i, g, n in SAVED if ("/api/favorites/", i) in toggled], "visited": []}


def friend_act(form):
    """POST /api/friends/ : les codes de src/pages/api/friends.ts."""
    action, i = form.get("action"), form.get("id")
    if action == "request":
        name = form.get("handle", "").lstrip("@").lower()
        if name == "essai-fictif":
            return 422, {"error": "toi", "message": "C’est ton propre pseudo."}
        if not 3 <= len(name) <= 24:
            return 422, {"error": "pseudo", "message": "Un pseudo fait 3 à 24 caractères\u00a0: lettres minuscules, chiffres ou tirets."}
        outgoing.append({"id": f"01ENVOI{len(outgoing)}", "name": name})
        return 200, {"ok": "envoyee", "id": outgoing[-1]["id"]}
    if action == "block" and i not in [r["id"] for r in incoming]:  # comme blockRequester : seulement une demande reçue
        return 404, {"error": "introuvable", "message": "Cette demande n’existe plus."}
    for rows, code in ((incoming, "refusee"), (outgoing, "annulee"), (friends, "retire")):
        for row in [r for r in rows if r["id"] == i]:
            rows.remove(row)
            if action == "accept":
                friends.insert(0, {**row, "cafes": 1, "last": []})
            return 200, {"ok": "amis" if action == "accept" else "bloque" if action == "block" else code}
    return 404, {"error": "introuvable", "message": "Cette demande n’existe plus."}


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


def fields(kind, body):
    """Les champs d'un envoi, répétitions comprises ; d'un fichier, son nom seulement."""
    if "multipart" not in kind:
        return urllib.parse.parse_qsl(body, keep_blank_values=True)
    parts = [p.split("\r\n\r\n", 1) for p in body.split("--" + kind.split("boundary=")[1].strip('"')) if "\r\n\r\n" in p]
    return [(h.split('name="')[1].split('"')[0], h.split('filename="')[1].split('"')[0] if 'filename="' in h else v[:-2]) for h, v in parts]


class Site(BaseHTTPRequestHandler):
    def reply(self, status, body, headers={}):
        if status == "muet":
            return time.sleep(25)
        data = json.dumps(reel.leave(body) if reel else body).encode() if not isinstance(body, bytes) else body
        self.send_response(status)
        if "content-type" not in headers:
            self.send_header("content-type", "application/json" if not isinstance(body, bytes) else "text/html")
        self.send_header("content-length", str(len(data)))
        for name, value in headers.items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(data)

    def met(self, method):
        """`--vraies-photos` : la demande traduite, la variante en place. Vrai : hors ligne, la connexion se ferme sans réponse."""
        self.path = reel.enter(self.path)
        reel.play(scenario())
        if scenario() == "horsligne":
            print(method, self.path.split("?")[0], "horsligne", flush=True)
        return scenario() == "horsligne"

    def copains(self, url, mine):
        """`copains`, `copainsneuf` : la phrase des amis sur la première tranche du journal d'un café, d'où que vienne la réponse."""
        if url.path == "/api/me/journal/" and scenario() in ("copains", "copainsneuf") and "cafeId=" in url.query and "apres=" not in url.query and isinstance(mine[1], dict) and mine[1].get("signedIn"):
            return (mine[0], {**mine[1], "friendsHere": "lea et 2 amis ont un tampon ici."}, *mine[2:])
        return mine

    def do_GET(self):
        if reel and self.met("GET"):
            return
        url = urllib.parse.urlparse(self.path)
        ids = urllib.parse.parse_qs(url.query).get("ids", [""])[0].split(",")
        print("GET", url.path, scenario(), flush=True)
        before = dict(seen)  # une réponse lente dit l'état d'avant l'attente
        if scenario() == "lent":
            time.sleep(4)
        if scenario() == "sourd":
            return time.sleep(25)  # au-delà du délai de l'app
        if url.path == "/api/auth/get-session":
            if scenario() in ("panne", "indispo"):
                return self.reply(503, {})
            since = account["since"] or int(time.time() * 1000) - (25 if scenario() == "vieux" else 1) * 3600 * 1000
            return self.reply(200, None if scenario() == "invite" else {"id": "01ESSAI0", "since": since, "user": {"id": "01ESSAI0"}, "session": {"createdAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(since / 1000))}})  # à plat pour -WCStampBase, comme le site pour le relais (-WCSiteBase)
        if url.path == "/api/auth/list-accounts":  # « apple » : le membre se connecte avec Apple (identifiant inventé)
            return self.reply(503, {}) if scenario() in ("panne", "indispo") else self.reply(401, {}) if scenario() == "invite" else self.reply(200, [{"providerId": "apple", "accountId": "000000.essai"}] if scenario() == "apple" else [])
        mine = reel and (faux_accueil.get(reel, url.path, url.query, scenario(), settings["device"]["dhab"]) or reel.get(url.path, url.query, scenario()))
        if mine:
            return self.reply(*self.copains(url, mine))
        mine = faux_club.get(url.path, url.query, scenario(), {"friends": friends, "incoming": incoming, "outgoing": outgoing}) or faux_ecrire.get(url.path, url.query, scenario()) or faux_passeport.get(url.path, url.query, scenario())
        if mine:
            mine = self.copains(url, mine)
            return self.reply(*mine[:1], reel.me("document", mine[1]) if reel and url.path == "/api/me/document/" and mine[1].get("signedIn") else mine[1], *mine[2:])
        if url.path == "/api/favorites/" and scenario() == "favoris":
            return self.reply(503, {"error": "indisponible"})
        if url.path == "/api/likes/":
            return self.reply(200, {"counts": {i: 5 + (("/api/likes/", i) in toggled) for i in ids}, "liked": [i for i in ids if ("/api/likes/", i) in toggled]})
        if url.path == "/api/favorites/":
            return self.reply(200, {"signedIn": scenario() != "invite", "favorites": [i for i in ids if ("/api/favorites/", i) in toggled]})
        part = url.path[8:].strip("/") if url.path.startswith("/api/me/") else None
        if part in ("", "friends", "contributions", "woffees", "settings", "favorites"):
            if scenario() == "indispo":
                return self.reply(503, {"error": "indisponible"})
            return self.reply(200, {"signedIn": False} if scenario() == "invite" else {"signedIn": True, **(reel.me(part, me_route(part, scenario())) if reel else me_route(part, scenario()))})
        cafe = urllib.parse.parse_qs(url.query).get("cafeId", [""])[0]
        if (url.path in ("/api/me/shop/", "/api/reviews/", "/api/me/journal/") or url.path.startswith("/api/me/bons/")) and scenario() in ("indispo", "noir"):
            return self.reply(503, {"error": "indisponible"})
        if url.path == "/api/me/shop/":
            return self.reply(200, boutique.shop(guest=scenario() == "invite", new=scenario() == "neuf"))
        if url.path.startswith("/api/me/bons/"):
            one = url.path[len("/api/me/bons/"):].strip("/")
            if not one and not cafe:
                return self.reply(400, {"error": "cafeId requis"})
            return self.reply(200, {"signedIn": False} if scenario() == "invite" else {"signedIn": True, **(boutique.detail(one) if one else boutique.cafe_bon(cafe))})
        if url.path == "/api/reviews/":  # le troisième avis de la fiche de test vient d'un auteur bloqué : il manque ici
            return self.reply(200, {"reviews": [{"id": i} for i in ("01AVISA", "01AVISB", "01AVISD", "01AVISE")], "tags": [], "mine": None})
        if url.path == "/api/me/journal/":
            if scenario() == "invite":
                return self.reply(200, {"signedIn": False})
            after = urllib.parse.parse_qs(url.query).get("apres", [""])[0]
            if after not in ("", "suite+1"):
                return self.reply(400, {"error": "apres invalide"})
            every = passages(cafe) if scenario() not in ("neuf", "copainsneuf") else []
            today = before.get((cafe, time.strftime("%Y-%m-%d")))
            if today:  # le tampon du jour entre au journal
                every.insert(0, {"id": "01DEMOVISITE", "day": time.strftime("%Y-%m-%d"), "status": today["c"], "drink": None, "cafe": {"id": cafe}, "note": None, "photo": None})
            here = {} if after else {"friendsHere": "lea et 2 amis ont un tampon ici." if scenario() in ("copains", "copainsneuf") else None}  # la première tranche seulement
            return self.reply(200, {"signedIn": True, "total": len(every), "passages": every[30:] if after else every[:30], "next": None if after or len(every) < 31 else "suite+1", **here})
        if url.path.startswith("/api/visits/") and url.path.endswith("/photo/"):
            f = HERE / "photo.jpg"
            return self.reply(200, f.read_bytes()) if f.exists() and scenario() != "sansphoto" else self.reply(404, b"")
        if url.path == "/api/visits/" and cafe:
            if scenario() == "invite":
                return self.reply(200, {"signedIn": False, "today": None, "visits": 0})
            v = seen.get((cafe, time.strftime("%Y-%m-%d")))
            return self.reply(200, {"signedIn": True, "today": v and {"id": "01DEMOVISITE", "confirmation": v["c"], "confirmedAt": v["at"] and v["at"] - (2 * 3600 * 1000 if scenario() == "retour" else 0)},
                                    "visits": sum(v["cafe"]["id"] == cafe for v in faux_passeport.visits()) if reel else sum(1 for c, _ in seen if c == cafe)})
        if url.path == "/fr/profil/contributions/":  # où mène le retrait d'une proposition
            return self.reply(200, b"<!doctype html><title>Contributions</title>")
        self.reply(404, b"<!doctype html><title>404</title>")

    def do_POST(self):
        raw, s = self.rfile.read(int(self.headers.get("content-length", 0))), scenario()
        if reel:
            if self.met("POST"):
                return
            raw = reel.enter(raw)
        mine = faux_accueil.post(self.path, raw, s) or faux_ecrire.post(self.path, self.headers.get("content-type", ""), raw, s)
        if mine:
            print("POST", self.path, s, flush=True)
            return self.reply(*mine)
        body = raw.decode(errors="replace")
        if self.path.startswith("/api/auth/") or self.path in ("/api/me/settings/", "/api/account/delete/"):
            print("POST", self.path, s, flush=True)  # ni adresse, ni code
            return self.reply(*account_act(self.path, body, s))
        form = dict(urllib.parse.parse_qsl(body, keep_blank_values=True))
        print("POST", self.path, s, {k: ("…" if k in ("lat", "lon") and v else v) for k, v in form.items()}, flush=True)  # jamais la position
        mine = faux_club.post(self.path, fields(self.headers.get("content-type", ""), body), s) or faux_passeport.post(self.path, s)
        if mine:
            return self.reply(*mine)
        if self.path in ("/api/likes/", "/api/favorites/") and s == "panne":
            return self.reply(503, {"error": "indisponible"})
        if self.path in ("/api/likes/", "/api/favorites/"):  # bascules : l'état vit ici, rien ne part vers le vrai site
            on = toggled.symmetric_difference_update({(self.path, form.get("cafeId"))}) or (self.path, form.get("cafeId")) in toggled
            return self.reply(200, {"liked": on, "count": 5 + on} if self.path == "/api/likes/" else {"favorite": on})
        if self.path in ("/api/friends/", "/api/contributions/retirer/") and s in ("panne", "invite"):
            return self.reply(503 if s == "panne" else 401, {"error": "indisponible"})
        if self.path == "/api/friends/":
            return self.reply(*friend_act(form))
        if self.path == "/api/contributions/retirer/":  # comme le site : une redirection, pas de JSON
            gone = [p for p in proposals if p["id"] == form.get("id") and p["canWithdraw"]]
            for p in gone:
                p.update(status="withdrawn", statusLabel="Retirée", canWithdraw=False)
            self.send_response(303)
            self.send_header("location", "/fr/profil/contributions/" + ("?retrait=ok" if gone else ""))
            self.send_header("content-length", "0")
            return self.end_headers()
        if self.path.startswith("/api/shop/"):
            if s == "avant":
                return time.sleep(25)
            status, body = boutique.post(self.path.split("/")[3], form, s)
            if s == "muet":
                return time.sleep(25)
            return self.reply(500, b"<!doctype html><title>500</title>") if s in ("casse", "noir") else self.reply(status, body.encode() if isinstance(body, str) else body)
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
        had = reel and {x["id"] for x in reel.held()}
        if day == today:
            faux_passeport.today[cafe] = (day, v["c"])  # il entre au journal du café et au Passeport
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
        context = [] if was or sticker else ["Liège entre dans ton passeport." if s == "neuf" else "Ton 13e café à Liège."]
        if reel and not was and day == today:
            lines, badges, context = reel.stamped(cafe, had, v["c"])
        total = sum(l["amount"] for l in lines)
        # « Et maintenant ? » (src/domain/ticket.ts) : le sticker à portée, la quête encore ouverte, l'avis. `quete` : la quête seule ; `avis` : l'avis seul ;
        # `ailleurs` : un lien que l'app ne sait pas suivre chez elle, donc la quête à sa place.
        goal = {"text": "Plus qu’un café à Liège pour décrocher le sticker Bronze\u00a0!", "href": "/fr/belgique/liege/?nonvisites=1#toutes", "cta": "Voir les cafés qui comptent"}
        if s == "ailleurs":
            goal["href"] = "/fr/belgique/namur/?nonvisites=1#toutes"
        quest = {"label": "Retourne dans un café de ton passeport.", "href": "/fr/passport/journal/?vue=cafes", "cta": "Voir mes cafés"}
        if s == "muet":
            time.sleep(25)  # enregistrée, mais la réponse n'arrive pas : au-delà du délai de l'app
            return
        self.reply(200, {
            "visit": {"id": "01DEMOVISITE", "cafeId": cafe, "visitedOn": day, "confirmation": v["c"], "confirmedAt": v["at"]},
            "back": back, "newBadges": badges, **({} if s == "ancien" else {"stickers": gains(badges)}), "woffees": total, "confirmed": confirmed, "secrets": 0,
            "ticket": {"status": status, "from": now - 400, "to": now, "lines": lines, "total": total, "back": sticker,
                       "context": context, "week": [], "quest": None if s == "avis" else quest, "next": None if s in ("quete", "avis") else goal, "review": 20,
                       "visitsHere": sum(x["cafe"]["id"] == cafe for x in faux_passeport.visits()) if reel else sum(1 for c, _ in seen if c == cafe), "visit": {"id": "01DEMOVISITE", "drink": None}},
        })

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8765), Site).serve_forever()

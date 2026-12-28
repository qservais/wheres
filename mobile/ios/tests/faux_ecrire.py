"""Écrire, dans le faux site (faux-site.py) : passages, avis, visites passées, propositions, document. Codes et phrases des vraies routes ; tout est inventé.

Scénarios : muet (l'écriture a lieu, sa réponse n'arrive jamais), refus (tout est refusé, avec la phrase du site), panne, invite, gerant (peut
répondre aux avis), semblable (un nouveau café ressemble à un autre : 409, puis accepté avec `autre=oui`), ferme (café fermé pour un temps),
ancien (le site d'avant : pas de `form`, la date redirige vers une page).
"""
import json, pathlib, re, time, urllib.parse
import faux_passeport

# Le troisième avis de la fiche de test (01AVISC) vient d'un auteur bloqué : il manque toujours.
AVIS = ("01AVISA", "01AVISB", "01AVISD", "01AVISE")
reviews, keys, replies, blocked, past = {}, {}, {}, set(), set()  # past : (cle, café) déjà comptés
proposals = []  # la liste de faux-site.py
DRINKS = {"espresso": "Espresso", "filtre": "Café filtre", "cappuccino": "Cappuccino", "flat-white": "Flat white", "latte": "Latte", "matcha": "Matcha", "chai": "Chai", "the": "Thé", "autre": "Autre"}
KINDS = ["hours", "exception", "closure", "address", "attribute", "photo", "other"]
# Les mots du site, lus dans son dépôt.
TEXTS = {k[8:]: v for k, v in json.loads((pathlib.Path(__file__).resolve().parents[3] / "src/i18n/fr.json").read_text()).items() if k.startswith("contrib.")}


def parse(kind, raw):
    """[(nom, valeur)] ; une photo vaut ses octets. JSON : [("json", …)]."""
    if kind.startswith("application/json"):
        return [("json", json.loads(raw or b"{}"))]
    if not kind.startswith("multipart/"):
        return urllib.parse.parse_qsl(raw.decode(), keep_blank_values=True)
    out = []
    for part in raw.split(b"--" + kind.split("boundary=")[1].encode())[1:-1]:
        head, _, value = part[2:-2].partition(b"\r\n\r\n")
        out.append((head.split(b'name="')[1].split(b'"')[0].decode(), value if b"filename=" in head else value.decode()))
    return out


def get(path, query, s):
    q = {k: v[0] for k, v in urllib.parse.parse_qs(query).items()}
    if path == "/api/contributions/form/":
        if s in ("panne", "ancien"):
            return 503 if s == "panne" else 404, {"error": "not_found"}
        cafe = q.get("cafe")
        week = [(d, "08:30", "18:00") for d in range(5)] + [(5, "09:00", "12:00"), (5, "13:30", "18:00")]
        return 200, {"cafe": {"id": cafe, "name": "Café Exemple", "address": "Rue de l’Exemple 1", "postalCode": "4000", "status": "temp_closed" if s == "ferme" else "published",
                              "hours": [{"weekday": d, "opens": o, "closes": c} for d, o, c in week]} if cafe else None,
                     "kinds": [{"kind": k, "label": TEXTS[f"kind.{k}"], "detail": TEXTS.get(f"kind.{k}.d")} for k in (KINDS if cafe else ["new_place"])],
                     "attributes": [{"id": "terrace", "label": "Terrasse", "present": True}, {"id": "dogs", "label": "Chiens bienvenus", "present": False}] if cafe else [], "texts": TEXTS}
    if path == "/api/me/document/":
        if s in ("panne", "indispo"):
            return 503, {"error": "indisponible"}
        return 200, {"signedIn": False} if s == "invite" else {
            "signedIn": True, "handle": "essai-fictif", "given": "Essai", "surname": "Fictif", "signature": "Essai Fictif", "city": "Liège", "memberNo": "WC-00000", "stickers": 10, "image": None,
            "since": "2026-10-16", "mrz": ["P<WHCFICTIF<<ESSAI".ljust(44, "<"), "WC00000".ljust(44, "<")]}
    if path.startswith("/api/owner/"):
        if s != "gerant":
            return 403, {"error": "Réservé au gérant."}
        return 200, {"cafes": [], "claims": []} if path == "/api/owner/" else {"reviews": [{"id": i, "author": "Membre", "body": "Bon café.", "reply": replies.get(i)} for i in AVIS]}
    if path == "/api/reviews/" and s != "indispo":
        on = s != "invite"
        groups = [("Dans la tasse", [("espresso", "Bon espresso"), ("matcha", "Bon matcha")]), ("Sur place", [("calme", "Calme"), ("terrasse", "Belle terrasse")])]
        form = {"canWrite": s != "neuf", "max": 280, "groups": [{"name": n, "tags": [{"tag": t, "label": l} for t, l in tags]} for n, tags in groups]}
        body = {"reviews": [{"id": i} for i in AVIS if i not in blocked], "tags": [], "mine": reviews.get(q.get("cafeId")) if on else None}
        return 200, body if s == "ancien" else {**body, "signedIn": on, "labels": {}, "form": form if on else None}
    return None


def post(path, kind, raw, s):
    p = path.strip("/").split("/")
    if not (path in ("/api/visits/past/", "/api/reviews/", "/api/contributions/") or len(p) == 4 and p[1] in ("visits", "reviews")):
        return None
    if s == "panne":
        return 503, {"error": "indisponible"}
    if s == "invite" and p[-1] != "report":
        return 401, b"Connexion requise"
    fields = parse(kind, raw)
    print("  ", [(k, f"{len(v)} octets" if isinstance(v, bytes) else v) for k, v in fields], flush=True)
    status, body = act(p, fields, dict(fields), s)
    return ("muet" if s == "muet" and status < 300 else status), body


def act(p, fields, f, s):
    no = s == "refus"
    if p[1] == "contributions":
        photo = f.get("photo")
        if photo and (photo[:2] != b"\xff\xd8" or b"GPS" in photo[:4000]):
            return 422, {"error": "contrib.err.photo", "message": "Photo refusée."}
        if no:
            return 422, {"error": "contrib.err.hours", "message": TEXTS["err.hours"]}
        if f["cle"] in keys:
            return 200, {"id": keys[f["cle"]]}
        if s == "semblable" and f.get("autre") != "oui":
            return 409, {"error": "contrib.match.title", "message": TEXTS["match.title"], "matches": [{"id": "01ESSAI00", "name": "Café Exemple", "address": "Rue de l’Exemple 1", "href": "/fr/belgique/liege/cafe-exemple/"}]}
        new = keys[f["cle"]] = f"01PROPOSEE{len(keys)}"
        proposals.insert(0, {"id": new, "day": time.strftime("%Y-%m-%d"), "name": f.get("nom", "Café Exemple"), "url": None, "kind": f["type"], "kindLabel": TEXTS[f"kind.{f['type']}"],
                             "status": "pending", "statusLabel": "En attente", "message": None, "canWithdraw": True})
        return 201, {"id": new}
    if p[1] == "reviews":
        if len(p) == 2:
            if no:
                return 422, {"error": "Les liens ne sont pas acceptés dans un avis."}
            new = f["cafeId"] not in reviews
            reviews[f["cafeId"]] = {"id": "01AVISMOI", "body": " ".join(f["body"].split()), "tags": [v for k, v in fields if k == "tags"], "status": "published"}
            return 200, {"review": reviews[f["cafeId"]], "woffees": 15 if new else 0, "secrets": 0}
        if p[3] == "delete":
            mine = [c for c, r in reviews.items() if r["id"] == p[2]]
            for c in mine:
                del reviews[c]
            return (200, {"balance": faux_passeport.state["woffees"]}) if mine else (404, {"error": "Avis introuvable"})
        if p[3] == "reply":
            if s != "gerant":
                return 403, {"error": "Réservé au gérant."}
            if p[2] in replies:
                return 409, {"error": "Tu as déjà répondu à cet avis."}
            replies[p[2]] = f["body"]
            return 200, {"body": f["body"]}
        if p[3] == "block":
            blocked.add(p[2])
        return 200, {"blocked": True} if p[3] == "block" else {"reported": True}
    if p[2] == "past":
        items = f["json"].get("items", [])
        if no or not 0 < len(items) <= 60:
            return 422, {"error": "60 cafés au plus par envoi"}
        cle = f["json"].get("cle")
        if cle is not None and not re.fullmatch(r"[A-Za-z0-9_-]{8,64}", str(cle)):
            return 422, "Clé d’envoi invalide".encode()
        items = [i for i in items if (cle, i["cafeId"]) not in past]
        past.update((cle, i["cafeId"]) for i in items if cle)
        faux_passeport.added.update({i["cafeId"]: i.get("visitedOn") for i in items})
        return 200, {"added": len(items), "woffees": 5 * len(items), "newBadges": [], "stickers": [], "completedCities": []}
    known = next((v for v in faux_passeport.visits() if v["id"] == p[2]), None)
    if not known:
        return 404, b"Visite introuvable"
    if p[3] == "delete":
        faux_passeport.gone.add(p[2])
        return 200, {"balance": faux_passeport.state["woffees"]}
    mine = faux_passeport.edits.setdefault(p[2], {})
    if p[3] == "date":
        if no or known["status"] == "confirmed" or f["visitedOn"] > time.strftime("%Y-%m-%d"):
            return 422, {"error": "date", "message": "Date pas changée\u00a0: elle est dans le futur, ou tu as déjà un passage ce jour-là dans ce café."}
        mine["day"] = f["visitedOn"]
        return 200, b"<!doctype html><title>Journal</title>" if s == "ancien" else {"visitedOn": f["visitedOn"]}
    if p[3] == "drink":
        mine["drink"] = DRINKS.get(f["drink"])
        return 200, {"drink": f["drink"] or None}
    if no:
        return 422, "Photo refusée\u00a0: 8 Mo maximum, JPEG, PNG, WebP ou HEIC.".encode()
    if f.get("note", "").strip():
        mine["note"] = f["note"].strip()
    if f.get("photo"):
        mine["photo"] = f"/api/visits/{p[2]}/photo/"
    return 200, {"ok": True}

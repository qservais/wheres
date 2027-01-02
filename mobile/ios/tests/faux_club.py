"""Membres, classement, villes, textes, gérant, revendication et Gestion du faux site (faux-site.py). Formes et refus : docs/api-mobile.md.

Tout est inventé, l'état vit le temps du script, `/reset/` le remet à neuf. Scénarios : gerant (gère le Café Exemple, et administre : la Gestion répond 404 aux
autres), vieux (gérant et admin, connexion de plus d'un jour : aucune décision ne passe), invite, panne et indispo (503), muet (l'envoi est enregistré,
sa réponse n'arrive pas), neuf (rien, pas de pseudo), prive (profil privé, classé, une couronne), sanscouronne (classé, aucune couronne), horscourse (un pseudo, ni public ni classé), attend (gérant : un seul avis, sans réponse), concurrent (gérant : la fiche change entre la lecture et l'envoi, 409).
Bons au comptoir : K7MZ-3QXA passe une fois, DEJA-UTIL a servi, AILL-EURS est d'un autre café, ATTE-NDRE répond 429, le reste est inconnu.
"""
import copy, time, urllib.parse

CAFE = {"id": "01ESSAI00", "name": "Café Exemple", "address": "Rue de l’Exemple 1", "website": "https://cafe-exemple.example/", "phone": "+32 4 000 00 00", "instagram": None, "facebook": None,
        "url": "/fr/belgique/liege/cafe-exemple/"}
OTHER = {"id": "01ESSAI02", "name": "Chez Personne", "address": "Place Inventée 2"}
DOWN = 503, {"error": "indisponible"}, {"Retry-After": "5"}
SIGN_IN = 401, b"Connexion requise", {}
NONE = 404, {"error": "not_found"}, {}
SEES = "Une fois amis, chacun voit les cafés où l’autre a un tampon. Jamais ses notes ni ses photos."


def ago(n):
    return time.strftime("%Y-%m-%d", time.localtime(time.time() - n * 86400))


def stamp(n):
    return ago(n) + "T09:00:00.000Z"


def case(id, kind, label, name, value, rows=(), says=None, status="pending", **more):
    has = kind != "new_place"
    return {"id": id, "name": name, "kind": kind, "kindLabel": label, "status": status, "receivedAt": stamp(more.pop("days", 1)), "author": {"accepted": 3}, "photo": None, "stale": False,
            "cafe": {"id": "01ESSAI00", "name": CAFE["name"], "address": CAFE["address"], "postalCode": "4000", "status": "published", "city": "Liège", "url": CAFE["url"], "hours": HOURS} if has else None,
            "says": says, "rows": [dict(zip(("label", "before", "after", "changed"), r)) for r in rows], "text": None, "value": {"kind": kind, **value}, "near": [], "twins": [], "history": [], "source": None,
            "memberReason": None, "blocked": None, "warning": None, "managerMustKnow": has, **more}


HOURS = [{"weekday": d, "opens": "08:30", "closes": "18:00"} for d in range(6)]


def fresh():
    return {
        "owner": {"cafe": dict(CAFE), "pending": {"name": None, "address": None, "photos": 0}, "hours": copy.deepcopy(HOURS), "turn": 0,
                  "exceptions": [{"date": ago(-3), "closed": True, "opens": None, "closes": None, "note": "Inventaire"}],
                  "reviews": [{"id": "01AVISA", "author": "noe-fictif", "body": "Un filtre très doux, et de la place pour lire.", "reply": None},
                              {"id": "01AVISB", "author": "Membre", "body": "Service souriant.", "reply": "Merci, à bientôt !"}]},
        "claims": {}, "used": {"DEJA-UTIL"}, "log": [],
        "cases": [
            case("01CASHEURES", "hours", "Horaires", CAFE["name"], {"days": {"0": [{"opens": "09:00", "closes": "17:00"}], "6": []}},
                 [("Lundi", "8 h 30–18 h", "9 h–17 h", True), ("Dimanche", "Fermé", "Fermé", False)], days=4, text="Vu sur la porte.",
                 twins=[{"id": "01CASJUMEAU", "same": True, "open": True, "says": "Lundi : 9 h–17 h", "at": stamp(2), "photo": None}]),
            case("01CASLIEU", "new_place", "Nouveau café", "Brûlerie Imaginaire", {"address": "Rue Fictive 9", "postalCode": "4000"}, says="Brûlerie Imaginaire, Rue Fictive 9",
                 near=[{"name": OTHER["name"], "address": OTHER["address"], "url": "/fr/belgique/liege/chez-personne/"}], blocked="Nouveau café : la fiche se crée d’abord. Demande à Claude de l’ajouter au guide."),
            case("01CASBLOQUE", "address", "Adresse", CAFE["name"], {"address": "Rue Nouvelle 3", "postalCode": "4000", "moved": True}, [("Adresse", "Rue de l’Exemple 1", "Rue Nouvelle 3", True)],
                 stale=True, blocked="La fiche a changé depuis cette proposition : relis la comparaison d’abord."),
            case("01CASFAIT", "attribute", "Équipement", CAFE["name"], {"attribute": "terrasse", "value": "yes"}, [("Terrasse", "Non", "Oui", True)], status="accepted", days=9, source="Appel au café",
                 history=[{"action": "Validé", "by": "toi", "at": stamp(8)}]),
        ],
    }


state = fresh()
STATUS = {"pending": "En attente", "review": "À vérifier", "accepted": "Acceptée", "refused": "Pas retenue", "duplicate": "Doublon"}


def is_open(c):
    return c["status"] in ("pending", "review")


def shown(c, s):
    out = {k: v for k, v in c.items() if k not in ("blocked", "warning", "managerMustKnow")}
    acts = ((["review"] if c["stale"] else []) + ([] if c["blocked"] else ["accept"]) + (["correct"] if c["cafe"] else []) + ["refuse"] + (["duplicate"] if c["twins"] else [])) if is_open(c) \
        else ["undo"] if c["status"] == "accepted" else ["reopen"]
    after = None if is_open(c) else next((x["id"] for x in state["cases"] if is_open(x)), None)
    return {**out, "statusLabel": STATUS[c["status"]], "next": after, "decision": {"confirm": s == "vieux", "blocked": c["blocked"], "warning": c["warning"], "managerMustKnow": c["managerMustKnow"],
            "undoNote": "La fiche reprend sa valeur d’avant." if c["status"] == "accepted" else None, "actions": acts}}


def queue(q):
    status = q.get("statut")
    rows = [c for c in state["cases"] if (is_open(c) if not status else status in ("all", c["status"])) and q.get("type") in (None, c["kind"]) and (not q.get("cafe") or q["cafe"] == "cafe-exemple" and c["cafe"])]
    choice = lambda pairs: [{"id": k, "label": v} for k, v in pairs]
    return {"total": len(rows), "reopen": [], "active": {k: q.get(k) for k in ("statut", "type", "ville", "cafe")},
            "filters": {"statut": choice([("all", "Tous"), *STATUS.items()]), "type": choice({c["kind"]: c["kindLabel"] for c in fresh()["cases"]}.items()), "ville": ["Liège"], "cafe": choice([("cafe-exemple", CAFE["name"])])},
            "contributions": [{"id": c["id"], "name": c["name"], "city": "Liège", "kind": c["kind"], "kindLabel": c["kindLabel"], "status": c["status"], "statusLabel": STATUS[c["status"]],
                               "says": c["says"] or c["rows"][0]["after"], "reports": 1 + len(c["twins"]), "conflict": False, "photo": False, "receivedAt": c["receivedAt"], "late": c["receivedAt"] < stamp(3)} for c in rows]}


def member(handle, s, world):
    known = {"essai-fictif": 3, "noe-fictif": 4, "lou-fictive": 7}  # tout autre pseudo : privé ou inconnu, même réponse
    if handle not in known:
        return NONE
    has = lambda rows: next((r["id"] for r in rows if r["name"] == handle), None)
    kind, id = ("self", None) if handle == "essai-fictif" else ("friends", None) if has(world["friends"]) else ("in", has(world["incoming"])) if has(world["incoming"]) else ("out", None) if has(world["outgoing"]) else ("none", None)
    place = {"name": CAFE["name"], "url": CAFE["url"]}
    return 200, {"signedIn": s != "invite", "handle": handle, "rank": {"lou-fictive": 1, "noe-fictif": 2}.get(handle), "cafes": known[handle], "stickerCount": 1, "friend": None if s == "invite" else {"state": kind, "id": id},
                 "sees": SEES, "crowns": [{**place, "address": CAFE["address"], "cityName": "Liège", "art": None}] if handle in ("lou-fictive", "essai-fictif") else [],
                 "visas": [{"slug": "liege", "name": "Liège", "countryName": "Belgique", "cafes": known[handle], "complete": False, "stamp": None}],
                 "stickers": [{"id": "bronze:liege", "name": "Liège · Bronze", "description": "5 cafés de Liège.", "family": "ville", "art": "/brand/stickers/png/02-bronze-5.png"}],
                 "stamps": [place], "reviews": [{"id": "01AVISA", "body": "Un filtre très doux, et de la place pour lire.", "month": ago(20)[:7], "cafe": place}] if handle == "noe-fictif" else []}, {}


def ranking(q, s):
    names = [("lou-fictive", 7, 420), ("noe-fictif", 4, 260), ("essai-fictif", 3, 370)]
    rows = [] if q.get("ville") else [{"rank": i + 1, "handle": h, "cafes": n, "woffees": w, "url": f"/fr/membres/{h}/", "me": s not in ("invite", "neuf") and h == "essai-fictif"} for i, (h, n, w) in enumerate(names)]
    me = None if s == "invite" else {"rank": 4, "cafes": 0, "woffees": 0, "rankingOptIn": False, "url": None, "next": None} if s == "neuf" \
        else {"rank": 3, "cafes": 3, "woffees": 370, "rankingOptIn": True, "url": "/fr/membres/essai-fictif/", "next": {"handle": "noe-fictif", "cafes": 1, "passes": True}}
    return {"signedIn": s != "invite", "period": "month" if q.get("periode") == "mois" else "all", "city": q.get("ville"), "cities": [{"slug": "liege", "name": "Liège"}], "rows": rows, "me": me}


def city():
    stops = [{"id": f"01ESSAI0{i}", "name": n, "fact": "Une adresse inventée pour l’essai.", "note": None, "hours": None} for i, n in enumerate(("Café Exemple", "Comptoir Fictif", "Chez Personne"))]
    page = lambda kind, slug, label, meters, art: {"kind": kind, "slug": slug, "url": f"/fr/belgique/liege/{kind}/{slug}/", "label": label, "title": f"{label} à Liège", "intro": "Trois cafés fictifs.", "faq": [],
                                                   "sticker": art, "tourMeters": meters, "cafes": stops}
    return {"slug": "liege", "name": "Liège", "countryName": "Belgique", "url": "/fr/belgique/liege/", "cafeCount": 6, "intro": ["Un guide fictif, pour l’essai."], "method": ["On vérifie tout, sauf ici."],
            "faq": [{"q": "Ces cafés existent-ils ?", "a": "Non, ils sont inventés.", "links": [{"name": "Café Exemple", "url": CAFE["url"]}]}],
            "pages": [page("cafes", "brunch", "Brunch", None, None), page("quartier", "carre", "Le Carré", 850.0, "/brand/stickers/png/quartiers/guillemins.png")]}


def text(name):
    """Le titre et la date du site ; le texte est inventé. Avec `--vraies-photos`, le vrai texte (faux_reel.py)."""
    urls = {"methode": "/fr/methode/", "horaires": "/fr/methode/horaires/"}
    titles = {"methode": "Notre méthode", "horaires": "Comment vérifions-nous les horaires ?", "confidentialite": "Politique de confidentialité", "conditions": "Conditions d'utilisation", "mentions-legales": "Mentions légales"}
    span = lambda t, **k: {"text": t, **k}
    return {"page": name, "url": urls.get(name, f"/fr/{name}/"), "title": titles[name], "updated": "Mise à jour : 25 décembre 2026", "blocks": [
        {"type": "text", "spans": [span("Un texte d’essai, "), span("inventé", strong=True), span(", avec "), span("un lien", href="/fr/methode/"), span(".")]},
        {"type": "heading", "id": "amis", "spans": [span("Entre amis")]}, {"type": "list", "items": [[span("Un point.")], [span("Un autre, "), span("en italique", em=True), span(".")]]},
        {"type": "heading", "id": "mesure", "spans": [span("Mesure")]}, *([{"type": "consent"}] if name == "confidentialite" else []),
        {"type": "table", "caption": "Un tableau", "head": ["Quoi", "Combien de temps"], "rows": [[[span("Un exemple")], [span("Un jour")]]]},
        {"type": "heading", "id": "suppression", "spans": [span("Suppression")]}, {"type": "text", "spans": [span("Fin du texte d’essai.")]}]}


def seen():
    return {"infos": f"i{state['owner']['turn']}", "hours": f"h{state['owner']['turn']}"}


def get(path, query, s, world):
    """(statut, corps, en-têtes), ou None : pas une route d'ici. `world` : les amis et demandes de faux-site.py."""
    q, p = {k: v[0] for k, v in urllib.parse.parse_qs(query).items()}, path.strip("/").split("/")[1:]
    crowns = p == ["me", "crowns"]
    if not p or not crowns and p[0] not in ("members", "leaderboard", "cities", "pages", "owner", "claims", "gestion"):
        return None
    if s in ("panne", "indispo"):
        return DOWN
    if crowns:
        if s == "invite":
            return 200, {"signedIn": False}, {}
        one = {"name": CAFE["name"], "address": CAFE["address"], "cityName": "Liège", "url": CAFE["url"], "art": None}
        return 200, {"signedIn": True, "listed": s not in ("neuf", "horscourse"), "hasHandle": s != "neuf", "crowns": [] if s in ("neuf", "sanscouronne", "horscourse") else [one]}, {}
    manager = s in ("gerant", "vieux", "concurrent", "attend")
    if p[0] == "members" and len(p) == 2:
        return member(p[1], s, world)
    if p[0] == "leaderboard":
        return 200, ranking(q, s), {}
    if p[0] == "cities":
        return (200, city(), {}) if p[1:] == ["liege.json"] else NONE
    if p[0] == "pages":
        name = p[-1].removesuffix(".json")
        return (200, text(name), {}) if name in ("methode", "horaires", "confidentialite", "conditions", "mentions-legales") else NONE
    if p[0] == "claims":
        id = q.get("cafeId")
        if id not in (CAFE["id"], OTHER["id"]):
            return NONE
        if s == "invite":
            return 200, {"signedIn": False}, {}
        mine, claim = manager and id == CAFE["id"], state["claims"].get(id)
        return 200, {"signedIn": True, "cafe": {"id": id, "name": CAFE["name"] if id == CAFE["id"] else OTHER["name"]}, "domain": "cafe-exemple.example" if id == CAFE["id"] else None, "email": "essai@example.test",
                     "state": "manager" if mine else "pending" if claim else "none", "claim": None if mine else claim}, {}
    if p[0] == "owner":
        if s == "invite":
            return 200, {"signedIn": False}, {}
        if len(p) == 1:
            names = {CAFE["id"]: CAFE["name"], OTHER["id"]: OTHER["name"]}
            return 200, {"signedIn": True, "cafes": [{k: state["owner"]["cafe"][k] for k in ("id", "name", "address")}] if manager else [],
                         "claims": [{"id": c["id"], "cafeId": i, "cafeName": names[i], "sentOn": c["sentOn"], "status": "pending", "statusLabel": "En attente"} for i, c in state["claims"].items()]}, {}
        if not manager or p[1] != CAFE["id"]:
            return 403, "Accès refusé".encode(), {}
        owner = {k: v for k, v in state["owner"].items() if k != "turn"}
        if s == "attend":
            owner["reviews"] = owner["reviews"][:1]
        return 200, {"signedIn": True, "seen": seen(), **owner}, {}
    if s == "invite":
        return SIGN_IN
    if s not in ("gerant", "vieux"):
        return 404, b"", {}
    if p[1:] == ["contributions"]:
        return 200, {"signedIn": True, **queue(q)}, {}
    if p[1:2] == ["contributions"]:
        c = next((c for c in state["cases"] if c["id"] == p[2]), None)
        return (200, {"signedIn": True, **shown(c, s)}, {}) if c else NONE
    if p[1:] == ["historique"]:
        return 200, {"signedIn": True, "decisions": state["log"], "next": None}, {}
    return NONE


def lost(s, status, body):
    return ("muet" if s == "muet" else status), body, {}


def post(path, form, s):
    """Pareil pour les envois. `form` : la liste des champs, répétitions comprises."""
    f, p = dict(form), path.strip("/").split("/")[1:]
    if path == "/reset/":
        state.update(fresh())
        return None  # faux_passeport remet le sien ensuite
    reply = p[:1] == ["reviews"] and p[-1:] == ["reply"]
    if not p or p[0] not in ("owner", "claims", "gestion") and p != ["shop", "validate"] and not reply:
        return None
    if s in ("panne", "indispo"):
        return DOWN
    if s == "invite":
        return SIGN_IN
    manager, owner = s in ("gerant", "vieux", "concurrent", "attend"), state["owner"]
    if p[0] == "claims":
        id = f.get("cafeId")
        if id not in (CAFE["id"], OTHER["id"]):
            return 404, {"error": "Café introuvable."}, {}
        if manager and id == CAFE["id"] or id in state["claims"]:
            return 409, {"error": "Une demande est déjà en cours pour ce café."}, {}
        if "@" not in f.get("proEmail", ""):
            return 422, {"error": "Adresse e-mail professionnelle invalide."}, {}
        if f.get("proofType") == "phone_callback" and not f.get("proofRef"):
            return 422, {"error": "Donne-nous le numéro professionnel où te rappeler."}, {}
        if f.get("proofType") == "document" and not f.get("document"):
            return 422, {"error": "Joins un justificatif : PDF ou photo, 8 Mo maximum."}, {}
        token = "wheres-coffee=INVENTE" if f.get("proofType") == "domain_challenge" else None
        state["claims"][id] = {"id": f"01DEMANDE{len(state['claims'])}", "proEmail": f["proEmail"], "proofType": f.get("proofType"), "challengeToken": token, "sentOn": ago(0)}
        return lost(s, 201, {"claim": {"id": state["claims"][id]["id"], "status": "pending", "challengeToken": token}})
    if p == ["shop", "validate"]:
        code = f.get("code", "")
        if not code:
            return 400, b"code requis", {}
        if code == "ATTE-NDRE":
            return 429, {"error": "trop d’appels"}, {"Retry-After": "60"}
        if code in state["used"]:
            return 409, {"error": "Code déjà utilisé."}, {}
        if code == "AILL-EURS" or not manager:
            return 403, {"error": "Ce bon est pour un autre café."}, {}
        if code != "K7MZ-3QXA":
            return 404, {"error": "Code inconnu."}, {}
        state["used"].add(code)
        return lost(s, 200, {"id": "01BON", "title": "Un filtre offert", "cafeId": CAFE["id"], "usedAt": stamp(0)})
    if reply:
        review = next((r for r in owner["reviews"] if r["id"] == p[1]), None)
        if not review or not manager:
            return (403, {"error": "Réservé au gérant du café."}, {}) if review else (404, {"error": "Avis introuvable."}, {})
        if review["reply"]:
            return 409, {"error": "Tu as déjà répondu à cet avis."}, {}
        if not 0 < len(f.get("body", "").strip()) <= 500:
            return 422, {"error": "Une réponse fait 1 à 500 caractères."}, {}
        review["reply"] = f["body"].strip()
        return lost(s, 200, {"reviewId": p[1], "cafeId": CAFE["id"], "body": review["reply"], "createdAt": stamp(0)})
    if p[0] == "owner":
        if not manager or p[1:] != [CAFE["id"]]:
            return 403, "Accès refusé".encode(), {}
        section, pending = f.get("section"), False
        if s == "concurrent" and section in ("infos", "hours") and owner["turn"] == 0:  # quelqu'un d'autre est passé, une fois
            owner["cafe"]["phone"], owner["hours"][0]["closes"], owner["turn"] = "+32 4 000 00 99", "19:00", 1
        if section in ("infos", "hours") and f.get("vu") not in (None, seen()[section]):
            return 409, {"error": "La fiche a changé depuis que tu l’as ouverte. Relis-la, puis recommence."}, {}
        if section == "infos":
            for k in ("website", "instagram", "facebook"):
                if f.get(k) and not f[k].startswith("https://"):
                    return 422, {"error": "Un lien commence par https://."}, {}
            for k in ("name", "address"):
                if f.get(k):
                    owner["pending"][k], pending = f[k], True
            owner["cafe"].update({k: f[k] or None for k in ("phone", "website", "instagram", "facebook") if k in f})
        elif section == "hours":
            owner["hours"] = [{"weekday": d, "opens": f[f"opens-{d}{n}"], "closes": f.get(f"closes-{d}{n}", "")} for d in range(7) for n in ("", "-2") if f.get(f"opens-{d}{n}") and f"closed-{d}" not in f]
        elif section == "exception":
            if not f.get("date") or f["date"] < ago(0):
                return 422, {"error": "Choisis une date à venir."}, {}
            closed = f.get("closed") == "on"
            day = {"date": f["date"], "closed": closed, "opens": None if closed else f.get("opens"), "closes": None if closed else f.get("closes"), "note": f.get("note") or None}
            owner["exceptions"] = sorted([e for e in owner["exceptions"] if e["date"] != day["date"]] + [day], key=lambda e: e["date"])
        elif section == "photo":
            if f.get("rights") != "on":
                return 422, {"error": "Confirme que tu as les droits sur cette photo."}, {}
            owner["pending"]["photos"], pending = owner["pending"]["photos"] + 1, True
        else:
            return 400, b"Section inconnue", {}
        owner["turn"] += section in ("infos", "hours")
        return lost(s, 200, {"pending": pending})
    if s not in ("gerant", "vieux") or p != ["gestion", "contributions"]:
        return 404, b"", {}
    if s == "vieux":
        return 403, {"error": "confirmer", "message": "Ta connexion date de plus de 24 h. Reconnecte-toi avant de décider."}, {}
    c, act = next((c for c in state["cases"] if c["id"] == f.get("id")), None), f.get("action")
    if not c or act not in shown(c, s)["decision"]["actions"]:
        return 422, {"error": "Cette proposition est déjà tranchée." if c else "Proposition introuvable."}, {}
    if act in ("accept", "correct") and not f.get("source"):
        return 422, {"error": "Dis comment tu as vérifié."}, {}
    if act in ("accept", "correct", "undo") and c["managerMustKnow"] and f.get("gerant") != "oui":
        return 422, {"error": "Cette fiche a un gérant : confirme qu’il est prévenu."}, {}
    if act == "refuse" and not f.get("raison"):
        return 422, {"error": "Donne une raison : le membre la lira."}, {}
    status, done, said = {"accept": ("accepted", "Validé", "Validé."), "correct": ("accepted", "Validé", "Validé."), "refuse": ("refused", "Refusé", "Refusé. Le membre lira ta raison."),
                          "duplicate": ("duplicate", "Regroupé", "Regroupé avec la proposition gardée."), "review": ("review", "Relu", "La comparaison repart de la fiche actuelle."),
                          "reopen": ("pending", "Rouvert", "De retour dans la file."), "undo": ("pending", "Annulé", "Annulé. La fiche a repris sa valeur d’avant.")}[act]
    c.update(status=status, source=f.get("source"), memberReason=f.get("raison"))
    if act == "review":
        c.update(stale=False, blocked=None)
    also = [v for k, v in form if k == "avec"]
    c["twins"] = [{**t, "open": t["open"] and t["id"] not in also} for t in c["twins"]]
    line = {"action": done, "by": "toi", "at": stamp(0)}
    c["history"].insert(0, line)
    state["log"].insert(0, {"id": f"01LIGNE{len(state['log'])}", "name": c["name"], "kind": c["kind"], "kindLabel": c["kindLabel"], **line})
    return 200, {"message": said}, {}

"""Le Passeport du faux site (faux-site.py) : GET /api/me/passport/, journal, month, year ; POST /api/me/stickers/ et /api/scc/reveal/.

Formes : docs/api-mobile.md. Membre, cafés, passages et chiffres inventés ; les stickers sont ceux que tout le monde voit sur le site.
Scénarios de plus : neuf (rien), attente (un sticker mérité, à demander), perdu (la demande l'attribue, sa réponse n'arrive pas), limite (la
première demande reçoit un 429, Retry-After 6), indispo (tout le Passeport répond 503), invite. `reset` remet les stickers à demander.
"""
import time, urllib.parse

ART = "/brand/stickers/png/"
CAFES = [("01ESSAI00", "cafe-exemple", "Café Exemple (Modèle)", "Outremeuse"), ("01ESSAI01", "comptoir-fictif", "Comptoir Fictif", "Centre"), ("01ESSAI02", "chez-personne", "Chez Personne", "Guillemins"),
         ("01ESSAI03", "tasse-imaginaire", "Tasse Imaginaire", "Hors-Château"), ("01ESSAI04", "le-cafe-invente", "Le Café Inventé", "Centre"), ("01ESSAI05", "filtre-et-fiction", "Filtre et Fiction", "Outremeuse")]
DRINKS = ["Flat white", "Café filtre", None, "Cappuccino", "Espresso"]
state = {"asked": 0, "won": False, "woffees": 370}
edits, gone, added = {}, set(), {}  # ce que faux_ecrire.py a changé
monde = None  # faux_reel.py (`--vraies-photos`) : ses cafés et ses passages prennent la place de ceux-ci
today = {}  # café -> (jour, statut) : le tampon que faux-site.py vient d'enregistrer


def day(ago):
    return time.strftime("%Y-%m-%d", time.gmtime(1798452000 - ago * 86400))  # autour du 28/12/2026, comme -WCNow


def place(i):
    c = CAFES[i % len(CAFES)]
    return {"id": c[0], "slug": c[1], "name": c[2], "citySlug": "liege", "cityName": "Liège", "countrySlug": "belgique"}


def visits(new=False):
    out = [{"id": "01DEMOVISITE", "day": d, "status": c, "drink": None, "cafe": {**next((place(n) for n, x in enumerate(CAFES) if x[0] == i), place(0)), "id": i}, "note": None, "photo": None} for i, (d, c) in today.items()]
    out += monde.visits() if monde else []
    for i in range(0 if new or monde else 44):
        status = "souvenir" if i > 40 else "declared" if i % 5 == 3 else "confirmed"
        d = day(2 + i * 8)
        out.append({"id": f"01DEMO{i:02d}", "day": None if i == 43 else d[:7] if i == 42 else d, "status": status, "drink": DRINKS[i % 5], "cafe": place(i),
                    "note": "En terrasse, avec un livre. La table du fond est la bonne." if i == 0 else None, "photo": "/api/visits/01DEMO02/photo/" if i in (2, 6) else None})  # 6 : au journal de la fiche aussi
    out += [{"id": f"01PASSE{i}", "day": d, "status": "souvenir", "drink": None, "cafe": {**(next((place(n) for n, x in enumerate(CAFES) if x[0] == c), place(0)) if monde else place(0)), "id": c}, "note": None, "photo": None} for i, (c, d) in enumerate(added.items())]
    return [{**v, **edits.get(v["id"], {})} for v in out if v["id"] not in gone]


def won(id, name, text, family, art, on="2026-11-02"):
    return {"id": id, "name": name, "description": text, "family": family, "art": ART + art + ".png", "seen": True, "awardedOn": on}


def goal(id, name, text, family, art, now, target, href="/fr/belgique/liege/?nonvisites=1#toutes"):
    return {"id": id, "name": name, "description": text, "family": family, "art": art and ART + art + ".png", "current": now, "target": target, "href": href}


STICKERS = [
    won("specialite", "Café de spécialité", "10 cafés de spécialité différents.", "habitudes", "46-specialite", "2026-12-20"),
    won("argent:liege", "Liège · Argent", "10 cafés de Liège.", "ville", "03-silver-10", "2026-12-12"),
    won("quartier:liege:guillemins", "Guillemins", "Tous les cafés du quartier Guillemins.", "quartier", "quartiers/guillemins", "2026-12-05"),
    won("tour-liege", "Tour de Liège", "Des cafés dans 5 quartiers de Liège.", "voyage", "31-tour-liege", "2026-11-28"),
    won("jy-retourne", "J’y retourne !", "3 cafés où tu es revenu, visites confirmées à des jours différents.", "habitudes", "15-jy-retourne", "2026-11-20"),
    won("weekend-cafe", "Weekend café", "5 cafés confirmés sur place un samedi ou un dimanche.", "habitudes", "28-weekend-cafe", "2026-11-14"),
    won("bronze:liege", "Liège · Bronze", "5 cafés de Liège.", "ville", "02-bronze-5"),
    won("premier-tampon", "Premier tampon", "Ta première visite confirmée sur place.", "bienvenue", "36-premier-tampon", "2026-10-17"),
    won("first-sip", "First Sip", "Ton premier café au passeport. Le début des ennuis.", "bienvenue", "01-first-sip", "2026-10-17"),
    won("bonjour-cafe", "Bonjour café", "Bienvenue dans Where’s Coffee.", "bienvenue", "48-bonjour-cafe", "2026-10-16"),
]
NEW = won("hors-sentiers", "Hors des sentiers", "5 cafés de Liège hors du Centre et du Carré.", "voyage", "30-hors-sentiers", "2026-12-28")
GOALS = [
    goal("or:liege", "Liège · Or", "19 cafés de Liège.", "ville", "04-half-city", 12, 19),
    goal("quartier:liege:hors-chateau", "Hors-Château", "Tous les cafés du quartier Hors-Château.", "quartier", "08-hors-chateau", 3, 4),
    goal("quartier:liege:outremeuse", "Outremeuse", "Tous les cafés du quartier Outremeuse.", "quartier", "07-outremeuse", 2, 4),
    goal("quartier:liege:centre", "Centre", "Tous les cafés du quartier Centre.", "quartier", "quartiers/centre", 4, 9),
    goal("quartier:liege:saint-paul-cathedrale", "Saint-Paul", "Tous les cafés du quartier Saint-Paul.", "quartier", "quartiers/saint-paul-cathedrale", 1, 5),
    goal("quartier:liege:longdoz-mediacite", "Longdoz", "Tous les cafés du quartier Longdoz.", "quartier", "quartiers/longdoz-mediacite", 0, 2),
    goal("quartier:liege:saint-jacques-avroy", "Avroy", "Tous les cafés du quartier Avroy.", "quartier", "quartiers/saint-jacques-avroy", 1, 3),
    goal("theme:liege:matcha", "Matcha Club", "Des cafés de Liège qui servent du matcha.", "theme", "18-matcha-club", 2, 5),
    goal("theme:liege:brunch", "Brunch", "Des cafés de Liège qui servent le brunch.", "theme", "19-brunch", 1, 5),
    goal("new-city", "Nouvelle ville", "Des cafés visités dans 2 villes.", "voyage", "27-new-city", 1, 2, None),
    goal("cafe-prefere", "Mon café préféré", "5 visites confirmées du même café, 5 jours différents.", "habitudes", "45-cafe-prefere", 3, 5, None),
    goal("grand-bonheur", "Petit café grand bonheur", "Ton premier avis publié.", "avis", "43-grand-bonheur", 0, 1, None),
]


def get(path, query, s):
    """(statut, corps, en-têtes), ou None : pas une route du Passeport."""
    q = {k: v[0] for k, v in urllib.parse.parse_qs(query).items()}
    if path not in ("/api/me/passport/", "/api/me/month/", "/api/me/year/") and not (path == "/api/me/journal/" and "cafeId" not in q or path == "/api/me/journal/" and (monde or q["cafeId"].startswith("01ESSAI"))):
        return None
    if s == "invite":
        return 200, {"signedIn": False}, {}
    if s == "indispo":
        return 503, {"error": "indisponible"}, {}
    empty, pending = not visits() if monde else s == "neuf", s in ("attente", "perdu", "limite") and not state["won"]
    if path == "/api/me/passport/":
        got = [] if empty else ([NEW] if state["won"] else []) + STICKERS
        return 200, {
            "signedIn": True, "woffees": 0 if empty else state["woffees"], "counts": {"cafes": 0 if empty else 12, "cities": 0 if empty else 1, "stickers": len(got)}, "pending": pending, "activeCity": None if empty else "liege",
            "cities": [] if empty else [{"slug": "liege", "name": "Liège", "countrySlug": "belgique", "cafes": 12, "discovered": True, "complete": False, "progress": {"current": 12, "target": 37, "hint": "Encore 25 cafés à découvrir."}, "firstDay": "2026-10-17", "stamp": "/brand/city-stamps/png/liege.png"}],
            "recent": [{k: v[k] for k in ("id", "day", "status", "drink", "cafe")} for v in visits(empty)[:5]], "stickers": got, "goals": [goal("first-sip", "First Sip", "Ton premier café au passeport. Le début des ennuis.", "bienvenue", "01-first-sip", 0, 1, None)] if empty else GOALS,
            "next": None if empty else {"id": "or:liege", "text": "Plus que 7 cafés à Liège pour décrocher le sticker Or !"}, "streak": {"weeks": 0 if empty else 3, "best": 0 if empty else 5, "joker": False, "thisWeek": not empty},
            "quest": None if empty else {"label": "Retourne dans un café de ton passeport.", "href": "/fr/passport/journal/?vue=cafes", "cta": "Voir mes cafés", "done": False, "woffees": 20}}, {}
    if path == "/api/me/journal/":
        every = visits(empty)
        rows = [v for v in every if (not q.get("cafeId") or v["cafe"]["id"] == q["cafeId"]) and (not q.get("statut") or v["status"] == q["statut"]) and (not q.get("annee") or (v["day"] or "").startswith(q["annee"]))]
        after = q.get("apres", "")
        if after and not after.startswith("suite+"):
            return 400, {"error": "apres invalide"}, {}
        at = int(after[6:]) if after else 0
        out = {"signedIn": True, "total": len(rows), "passages": rows[at:at + 30], "next": f"suite+{at + 30}" if len(rows) > at + 30 else None}
        if not after and not q.get("cafeId"):
            mine = {c[0]: [v for v in every if v["cafe"]["id"] == c[0]] for c in CAFES}
            out["filters"] = {"cities": [] if empty else [{"id": "01VILLE", "name": "Liège"}], "years": [] if empty else [2026], "statuses": ["confirmed", "declared", "souvenir"]}
            out["cafes"] = [{**place(i), "passages": len(mine[c[0]]), "lastDay": mine[c[0]][0]["day"], "status": mine[c[0]][0]["status"], "quartier": c[3]} for i, c in enumerate(CAFES) if mine[c[0]]]
            out["cafes"] += [{**v["cafe"], "passages": 1, "lastDay": v["day"], "status": "souvenir", "quartier": None} for v in every if v["cafe"]["id"] not in mine]
        return 200, out, {}
    if path == "/api/me/month/":
        names = {"2026-12": "décembre 2026", "2026-11": "novembre 2026", "2026-10": "octobre 2026"}
        m, order = q.get("m", "2026-12"), ["2026-10", "2026-11", "2026-12"]
        i = order.index(m) if m in order else 2
        return 200, {"signedIn": True, "off": False, "month": order[i], "label": names[order[i]], "current": i == 2, "previous": order[i - 1] if i else None, "next": order[i + 1] if i < 2 else None, "passages": 0 if empty else 4,
                     "figures": [] if empty else [{"value": 4, "unit": "passages"}, {"value": 4, "unit": "cafés différents"}, {"value": 2, "unit": "nouveaux cafés"}],
                     "lines": [] if empty else [{"id": "boisson", "title": "Ta boisson du mois", "name": "Flat white", "note": "2 de tes 3 boissons notées"}, {"id": "jour", "title": "Ton jour de café", "name": "Samedi", "note": None}],
                     "shareText": None if empty else f"Mon mois de {names[order[i]]} en cafés : 4 passages dans 4 cafés, dont 2 nouveaux."}, {}
    return 200, {"signedIn": True, "year": 2026, "passages": 0 if empty else 41, "shareText": None if empty else "Mon année 2026 en cafés : 12 cafés différents, 33 tampons sur place.", "quartiers": [] if empty else ["Centre", "Guillemins", "Hors-Château", "Outremeuse"], "stickers": [] if empty else STICKERS[:4],
                 "screens": [] if empty else [{"id": "cafes", "title": "Tes cafés", "value": 12, "name": None, "unit": "cafés différents", "note": "41 passages en tout.", "recap": "cafés différents"}, {"id": "boisson", "title": "Ta boisson la plus prise", "value": None, "name": "Flat white", "unit": "notée 9 fois cette année", "note": None, "recap": "boisson la plus prise"}]}, {}


def post(path, s):
    """Pareil pour les deux envois. « muet » à la place du statut : la réponse n'arrive jamais."""
    if path == "/reset/":
        state.update(asked=0, won=False, woffees=370)
        return 204, b"", {}
    if path == "/api/scc/reveal/":
        return 204, b"", {}
    if path != "/api/me/stickers/":
        return None
    if s == "invite":
        return 401, {"error": "connexion"}, {}
    if s == "indispo":
        return 503, {"error": "indisponible"}, {}
    state["asked"] += 1
    if s == "limite" and state["asked"] == 1:
        return 429, {"error": "trop d’appels"}, {"Retry-After": "6"}
    first = not state["won"] and s in ("attente", "perdu", "limite")
    if first:
        state.update(won=True, woffees=state["woffees"] + 50)
    if s == "perdu":
        return "muet", None, {}
    return 200, {"signedIn": True, "stickers": [{k: v for k, v in NEW.items() if k != "awardedOn"}] if first else [], "woffees": state["woffees"]}, {}

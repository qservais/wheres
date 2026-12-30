"""L'Accueil du faux site (`--vraies-photos`) : villes, édition publique et réponse du membre, à la forme de src/domain/accueil-view.ts.

Variantes, en plus de celles de faux_reel.py : habitue (« Comme d'hab »), tampon (« Dans ton carnet »), objectif (un café avant un sticker), bon (un bon qui finit), mise (sélection mise
en avant), pasdepage (ces routes répondent 404, comme un site d'avant). invite et neuf gardent leur sens. Namur, Maastricht et leurs cafés sont inventés ; Maastricht n'a pas de sélection.
"""
import json, os, time, urllib.parse

VILLES = [("liege", "Liège", "belgique", "Belgique", 50.6326, 5.5797), ("namur", "Namur", "belgique", "Belgique", 50.4669, 4.8675), ("maastricht", "Maastricht", "pays-bas", "Pays-Bas", 50.8514, 5.691)]
NOMS = {"namur": ["Atelier du Moulin fictif", "Le Confluent inventé", "Torréfaction Exemple", "Petit Comptoir modèle", "La Cour imaginaire"], "maastricht": ["Koffie Voorbeeld", "De Verzonnen Kop", "Brug en Boon"]}
said = []  # ce que l'app a dit de la suggestion


def day():
    return os.environ.get("WC_JOUR") or time.strftime("%Y-%m-%d")


def soon(hours):
    return time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime(time.time() + hours * 3600))


def cafes(reel, city):
    """Les cafés inventés d'une autre ville ; leurs photos sont empruntées, le temps d'une capture."""
    if city == "liege":
        return reel.cafes
    _, name, land, _, lat, lon = next(v for v in VILLES if v[0] == city)
    model = [c for c in reel.cafes if c.get("photo") and c.get("hours")]
    return [{**model[(i * 3 + len(city)) % len(model)], "id": f"01FAUX{city[:4].upper()}{i}", "key": f"faux{i}", "slug": n.lower().replace(" ", "-"), "name": n, "address": f"Rue Inventée {i + 1}", "postalCode": "0000",
             "lat": lat + i * .0011, "lon": lon + i * .0013, "quartier": "Centre" if i % 2 else "Bord de l’eau", "citySlug": city, "cityName": name, "countrySlug": land, "badges": []} for i, n in enumerate(NOMS[city])]


def ville(reel, v):
    return {"slug": v[0], "name": v[1], "countrySlug": v[2], "countryName": v[3], "lat": v[4], "lon": v[5], "timezone": "Europe/Brussels", "cafeCount": len(cafes(reel, v[0])), "url": f"/fr/{v[2]}/{v[0]}/",
            "stamp": f"/brand/city-stamps/png/{v[0]}.png", "map": None}


def pick(reel, slug):
    return next((c["id"] for c in reel.cafes if c["slug"] == slug), reel.cafes[0]["id"])


def shared(reel, v, s):
    land = f"/fr/{v[2]}/{v[0]}/"
    if v[0] == "liege":
        pair = [pick(reel, "mapa"), pick(reel, "slow-now")]
        choice = {"id": "01SELECTION", "theme": "brunch", "title": "Un brunch, ce week-end ?", "intro": None, "featured": s == "mise", "cafes": pair, "count": 7, "url": land + "cafes/brunch/?dabord=mapa,slow-now", "until": soon(30)}
        week = {"name": "Saint-Jacques / Avroy", "slug": "saint-jacques-avroy", "url": land + "quartier/saint-jacques-avroy/", "cafeCount": 3, "tourMeters": 900, "sticker": "/brand/stickers/png/quartiers/saint-jacques-avroy.png", "cafe": pick(reel, "grain-liege")}
        return choice, week
    mine = cafes(reel, v[0])
    if v[0] == "maastricht":
        return None, None
    return {"id": "01SELNAMUR", "theme": None, "title": "Au bord de l’eau", "intro": "Deux terrasses, une rivière.", "featured": False, "cafes": [mine[0]["id"], mine[2]["id"]], "count": 2, "url": None, "until": None}, None


def get(reel, path, query, s):
    q = dict(urllib.parse.parse_qsl(query, keep_blank_values=True))
    if path == "/api/cafes.json" and q.get("city") in NOMS:
        return 200, {"v": 1, "cafes": cafes(reel, q["city"])}, {}
    if path.startswith("/api/cafes/") and path.split("/")[3] in NOMS:
        c = next((c for c in cafes(reel, path.split("/")[3]) if path.endswith(f"/{c['slug']}.json")), None)
        return (200, {"v": 1, "cafe": c}, {}) if c else (404, {"error": "not_found"}, {})
    if path.startswith("/api/cities/") and path[12:-5] in NOMS:
        return 404, {"error": "not_found"}, {}
    if path == "/api/villes.json":
        return (404, {"error": "not_found"}, {}) if s == "pasdepage" else (200, {"v": 1, "cities": [ville(reel, v) for v in VILLES]}, {})
    public = path.startswith("/api/accueil/")
    if not public and path != "/api/me/accueil/":
        return None
    if s in ("panne", "indispo"):
        return 503, {"error": "indisponible"}, {}
    v = next((v for v in VILLES if v[0] == (path[13:-5] if public else q.get("ville"))), None)
    if s == "pasdepage" or not v:
        return 404, {"error": "not_found"}, {}
    choice, week = shared(reel, v, s)
    covers = [{"cafe": pick(reel, "grain-liege"), "angle": "Quartier Saint-Jacques / Avroy"}] if v[0] == "liege" else [{"cafe": c["id"], "angle": "Dans le guide"} for c in cafes(reel, v[0])]
    if public:
        return 200, {"v": 1, "city": ville(reel, v), "day": day(), "issue": 1, "covers": covers, "selection": choice, "quartier": week, "until": soon(9)}, {}
    if s == "invite":
        return 200, {"signedIn": False}, {}
    here, new = v[0] == "liege", s == "neuf"
    front = "escale" if "escale" in q else "carnet" if s in ("tampon", "timbre") and here else "dhab" if s in ("habitue", "objectif", "bon") and here else "magazine"
    usual = {"cafe": pick(reel, "grain-liege"), "reason": "Tu y es passé trois fois ce mois-ci.", "line": "Ton allongé du matin t’attend.", "drink": "allonge", "closed": False}
    reminder = {"kind": "premier", "woffees": 50} if new else None
    if here and s == "bon":
        reminder = {"kind": "bon", "id": "01BONFICTIF", "title": "Un café filtre offert", "cafeName": "The Coffee", "endsAt": soon(40), "lastDay": soon(39)[:10]}
    elif here and not new:
        reminder = {"kind": "objectif", "id": "quartier:liege:centre", "name": "Centre", "left": 1, "current": 5, "target": 6, "sticker": "/brand/stickers/png/quartiers/centre.png", "cafe": pick(reel, "corta-coffee")}
    return 200, {
        "signedIn": True, "v": 1, "city": v[0], "day": day(), "front": front, "firstName": "Camille", "cover": None,
        "suggestion": {"usual": usual, "different": {"cafe": pick(reel, "kito-cafe"), "reason": "Une adresse de ta liste à visiter."}, "surprise": {"cafe": pick(reel, "la-cafeiere"), "reason": "Un café en dehors de tes habitudes."}} if front == "dhab" else None,
        "stamp": {"visit": "01DEMOVISITE", "cafe": {"slug": "grain-liege", "name": "Grain", "quartier": "Saint-Jacques / Avroy"}, "time": "10:42", "first": True, "count": 1, "progress": {"visited": 11, "total": 38},
                  "stickers": [{"name": "Saint-Jacques", "art": "/brand/stickers/png/quartiers/saint-jacques-avroy.png"}] if s == "tampon" else []} if front == "carnet" else None,
        "reminder": reminder, "progress": {"visited": 0 if new or not here else 12, "total": len(cafes(reel, v[0]))}, "selection": choice, "quartier": week, "until": soon(9),
        "nearby": [] if new or not here else [{"cafe": pick(reel, "corta-coffee"), "bon": False, "ends": None}]}, {}


def post(path, raw, s):
    if path != "/api/comme-dhab/":
        return None
    form = dict(urllib.parse.parse_qsl(raw.decode(errors="replace")))
    said.append(form.get("action"))
    print("SUGGESTION", form.get("action"), flush=True)
    return (204, b"", {}) if form.get("action") else (200, {"hidden": True}, {})


if __name__ == "__main__":  # la forme des réponses, sans serveur ni réseau
    class Reel:
        cafes = [{"id": f"01{i}", "slug": s, "name": s, "photo": {"url": "x"}, "hours": [1], "badges": []} for i, s in enumerate(["grain-liege", "mapa", "slow-now", "corta-coffee"])]
    ask = lambda p, q, s: get(Reel, p, q, s)
    assert [c["slug"] for c in ask("/api/villes.json", "", "invite")[1]["cities"]] == ["liege", "namur", "maastricht"]
    assert ask("/api/accueil/maastricht.json", "", "invite")[1]["selection"] is None and ask("/api/accueil/nulle.json", "", "invite")[0] == 404
    assert [ask("/api/me/accueil/", "ville=liege" + e, s)[1]["front"] for e, s in (("", "actif"), ("", "habitue"), ("", "tampon"), ("&escale", "habitue"))] == ["magazine", "dhab", "carnet", "escale"]
    json.dumps(ask("/api/me/accueil/", "ville=namur", "actif"))
    print("ok")

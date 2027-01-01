"""L'Accueil du faux site (`--vraies-photos`) : villes, édition publique et réponse du membre, à la forme de src/domain/accueil-view.ts.

Variantes, en plus de celles de faux_reel.py : habitue (« Comme d'hab »), tampon (« Dans ton carnet »), tamponbon (le même, avec un bon qui finit), objectif (un café avant un sticker), bon (un bon qui
finit), mise (sélection mise en avant), loin (deux villes de plus, dans d'autres fuseaux ; un tampon y est aussi noté loin du café, comme sans vraies photos), pasdepage (ces routes répondent 404, comme
un site d'avant). invite et neuf gardent leur sens. Seule Liège est vraie : les autres villes du guide, leurs cafés et leurs rues sont inventés. Une adresse n'apparaît qu'une fois par page.
Pour l'essai : WC_JOUR (AAAA-MM-JJ, à l'heure qu'il est), WC_TAMPON_IL_Y_A (minutes depuis le tampon, 20 sans elle ; après deux heures, la page du jour reprend), WC_BON_FINIT (secondes avant la fin d'un
bon à deux pas). Le tampon et ce bon se datent à la première lecture, puis le temps passe : relancer le faux site pour recommencer.
"""
import datetime, json, os, time, urllib.parse
from zoneinfo import ZoneInfo
from faux_reel import quartier_slug

BRUXELLES = "Europe/Brussels"
VILLES = [("liege", "Liège", "belgique", "Belgique", 50.6326, 5.5797, BRUXELLES), ("namur", "Namur", "belgique", "Belgique", 50.4669, 4.8675, BRUXELLES), ("maastricht", "Maastricht", "pays-bas", "Pays-Bas", 50.8514, 5.691, "Europe/Amsterdam")]
# Posées en mer : aucune vraie rue sous leurs épingles. Leurs pays se rangent après les vrais : Liège reste la première ville.
LOIN = [("port-exemple", "Port-Exemple", "pays-exemple", "Pays-Exemple", 40.2, -72.5, "America/New_York"), ("kissa-modele", "Kissa-Modèle", "pays-modele", "Pays-Modèle", 34.5, 140.6, "Asia/Tokyo")]
NOMS = {"namur": ["Atelier du Moulin fictif", "Le Confluent inventé", "Torréfaction Exemple", "Petit Comptoir modèle", "La Cour imaginaire"], "maastricht": ["Koffie Voorbeeld", "De Verzonnen Kop", "Brug en Boon"],
        "port-exemple": ["Phare Imaginaire", "Dock Fictif", "Café du Quai inventé", "Le Ponton modèle", "Brûlerie Exemple"], "kissa-modele": ["Kissa Imaginaire", "Comptoir Fictif du Matin", "Filtre Inventé"]}
said = []  # ce que l'app a dit de la suggestion
masque = {"jour": None}  # la suggestion masquée ce jour-là, comme le cookie wc_dhab ; le réglage permanent vit dans faux-site.py
dates = {}  # instants posés à la première lecture


def now():
    t, asked = time.time(), os.environ.get("WC_JOUR")
    return t + (datetime.date.fromisoformat(asked) - datetime.datetime.fromtimestamp(t, ZoneInfo(BRUXELLES)).date()).days * 86400 if asked else t


def local(t, zone=BRUXELLES):
    return datetime.datetime.fromtimestamp(t, ZoneInfo(zone))


def iso(t):
    return time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime(t))


def soon(hours):
    return iso(now() + hours * 3600)


def villes(s):
    return VILLES + (LOIN if s == "loin" else [])


def cafes(reel, city):
    """Les cafés inventés d'une autre ville ; leurs photos sont empruntées, le temps d'une capture."""
    if city == "liege":
        return reel.cafes
    _, name, land, _, lat, lon, zone = next(v for v in VILLES + LOIN if v[0] == city)
    model = [c for c in reel.cafes if c.get("photo") and c.get("hours")]
    return [{**model[(i * 3 + len(city)) % len(model)], "id": f"01FAUX{city[:4].upper()}{i}", "key": f"faux{i}", "slug": quartier_slug(n), "name": n, "address": f"Rue Inventée {i + 1}", "postalCode": "0000", "timezone": zone,
             "lat": lat + i * .0011, "lon": lon + i * .0013, "quartier": "Centre" if i % 2 else "Bord de l’eau", "citySlug": city, "cityName": name, "countrySlug": land, "badges": [],
             **({} if land in ("belgique", "pays-bas") else {"exceptions": []})} for i, n in enumerate(NOMS[city])]  # pas de férié belge à l'autre bout du monde


def ville(reel, v):
    return {"slug": v[0], "name": v[1], "countrySlug": v[2], "countryName": v[3], "lat": v[4], "lon": v[5], "timezone": v[6], "cafeCount": len(cafes(reel, v[0])), "url": f"/fr/{v[2]}/{v[0]}/",
            "stamp": None if v in LOIN else f"/brand/city-stamps/png/{v[0]}.png", "map": None}


def pick(reel, slug):
    return next((c["id"] for c in reel.cafes if c["slug"] == slug), reel.cafes[0]["id"])


def lead(page, url):
    """Les identifiants de la page ouverte par `url`, dans l'ordre où l'app les montre (ClubScreen.lead) : ceux de `dabord` d'abord, s'ils y sont."""
    first = dict(urllib.parse.parse_qsl(urllib.parse.urlparse(url).query)).get("dabord", "").split(",")
    head = [c["id"] for slug in first for c in page if c["slug"] == slug]
    return head + [c["id"] for c in page if c["id"] not in head]


def shared(reel, v, s, top):
    """La sélection et le quartier de la semaine, sans les adresses de `top`, déjà plus haut. À Liège, tout vient des pages que l'app ouvre (/api/cities/liege.json)."""
    if v[0] != "liege":
        two = [c["id"] for c in cafes(reel, v[0]) if c["quartier"] == "Bord de l’eau" and c["id"] not in top][:2]
        return {"id": "01SEL" + v[0][:5].upper(), "theme": None, "title": "Au bord de l’eau", "intro": "Deux terrasses, une rivière.", "featured": False, "cafes": two, "count": 2, "url": None, "until": None} if len(two) == 2 else None, None
    by, choice, week = {c["id"]: c for c in reel.cafes}, None, None
    pages = {(p["kind"], p["slug"]): (p, [by[c["id"]] for c in p["cafes"] if c["id"] in by]) for p in (reel.data["city"] or {"pages": []})["pages"]}
    free = lambda page: [c for c in page if c["photo"] and c["status"] == "published" and c["id"] not in top]
    page, all = pages.get(("cafes", "brunch"), (None, []))
    two = free(all)[:2]
    if len(two) == 2:
        url = page["url"] + "?dabord=" + ",".join(c["slug"] for c in two)
        choice = {"id": "01SELECTION", "theme": "brunch", "title": "Un brunch, ce week-end ?", "intro": None, "featured": s == "mise", "cafes": lead(all, url)[:2], "count": len(page["cafes"]), "url": url, "until": soon(30)}
        top = {*top, *choice["cafes"]}
    page, all = pages.get(("quartier", "saint-jacques-avroy"), (None, []))
    if free(all):
        week = {"name": page["label"], "slug": page["slug"], "url": page["url"], "cafeCount": len(page["cafes"]), "tourMeters": page["tourMeters"], "sticker": page["sticker"], "cafe": free(all)[0]["id"]}
    return choice, week


def get(reel, path, query, s, dhab=True):
    """`dhab` : le réglage permanent du membre."""
    q = dict(urllib.parse.parse_qsl(query, keep_blank_values=True))
    autres = [v[0] for v in villes(s)[1:]]
    if path == "/api/cafes.json" and q.get("city") in autres:
        return 200, {"v": 1, "cafes": cafes(reel, q["city"])}, {}
    if path.startswith("/api/cafes/") and path.split("/")[3] in autres:
        c = next((c for c in cafes(reel, path.split("/")[3]) if path.endswith(f"/{c['slug']}.json")), None)
        return (200, {"v": 1, "timezone": c["timezone"], "cafe": c}, {}) if c else (404, {"error": "not_found"}, {})
    if path.startswith("/api/cities/") and path[12:-5] in autres:
        return 404, {"error": "not_found"}, {}
    if path == "/api/villes.json":
        return (404, {"error": "not_found"}, {}) if s == "pasdepage" else (200, {"v": 1, "cities": [ville(reel, v) for v in villes(s)]}, {})
    public = path.startswith("/api/accueil/")
    if not public and path != "/api/me/accueil/":
        return None
    if s in ("panne", "indispo"):
        return 503, {"error": "indisponible"}, {}
    v = next((v for v in villes(s) if v[0] == (path[13:-5] if public else q.get("ville"))), None)
    if s == "pasdepage" or not v:
        return 404, {"error": "not_found"}, {}
    here, new, today = v[0] == "liege", s == "neuf", local(now(), v[6])
    covers = [{"cafe": pick(reel, "grain-liege"), "angle": "Quartier Saint-Jacques / Avroy"}] if here else [{"cafe": c["id"], "angle": "Dans le guide"} for c in cafes(reel, v[0])]
    if public:
        choice, week = shared(reel, v, s, {covers[0]["cafe"]})
        below = (choice["cafes"] if choice else []) + ([week["cafe"]] if week else [])
        return 200, {"v": 1, "city": ville(reel, v), "day": str(today.date()), "issue": today.isocalendar()[1], "covers": [c for c in covers if c["cafe"] not in below], "selection": choice, "quartier": week, "until": soon(9)}, {}
    if s == "invite":
        return 200, {"signedIn": False}, {}
    at = dates.setdefault("tampon", now() - float(os.environ.get("WC_TAMPON_IL_Y_A") or 20) * 60)
    front = "escale" if "escale" in q else "carnet" if s in ("tampon", "tamponbon", "timbre") and here and now() < at + 7200 \
        else "dhab" if s in ("habitue", "objectif", "bon") and here and dhab and masque["jour"] != str(local(now()).date()) else "magazine"
    suggestion = {"usual": {"cafe": pick(reel, "grain-liege"), "reason": "Tu y es passé trois fois ce mois-ci.", "line": "Ton allongé du matin t’attend.", "drink": "allonge", "closed": False},
                  "different": {"cafe": pick(reel, "kito-cafe"), "reason": "Une adresse de ta liste à visiter."}, "surprise": {"cafe": pick(reel, "la-cafeiere"), "reason": "Un café en dehors de tes habitudes."}} if front == "dhab" else None
    reminder = {"kind": "premier", "woffees": 50} if new else None
    if here and s in ("bon", "tamponbon"):
        reminder = {"kind": "bon", "id": "01BONFICTIF", "title": "Un café filtre offert", "cafeName": "The Coffee", "endsAt": soon(40), "lastDay": str(local(now() + 39 * 3600).date())}
    elif here and not new and front != "carnet":
        reminder = {"kind": "objectif", "id": "quartier:liege:centre", "name": "Centre", "left": 1, "current": 5, "target": 6, "sticker": "/brand/stickers/png/quartiers/centre.png", "cafe": pick(reel, "corta-coffee")}
    top = {i["cafe"] for i in suggestion.values()} if suggestion else {covers[0]["cafe"]}  # le tampon est à Grain, la couverture de Liège aussi
    choice, week = shared(reel, v, s, top | ({reminder["cafe"]} if reminder and "cafe" in reminder else set()))
    progress, near = {"visited": 0 if new or not here else 12, "total": len(cafes(reel, v[0]))}, []
    if here and not new:
        left = os.environ.get("WC_BON_FINIT")
        ends = dates.setdefault("bon", now() + float(left)) if left else None
        near = [{"cafe": pick(reel, "corta-coffee"), "bon": bool(ends) and now() < ends, "ends": iso(ends) if ends and now() < ends else None, "saved": True}]  # fini, il reste « À visiter »
    return 200, {
        "signedIn": True, "v": 1, "city": v[0], "day": str(today.date()), "front": front, "firstName": "Camille", "cover": None, "suggestion": suggestion,
        "stamp": {"visit": "01DEMOVISITE", "cafe": {"slug": "grain-liege", "name": "Grain", "quartier": "Saint-Jacques / Avroy"}, "time": local(at, v[6]).strftime("%H:%M"), "until": iso(at + 7200), "first": True, "count": 1, "progress": progress,
                  "stickers": [{"name": "Saint-Jacques", "art": "/brand/stickers/png/quartiers/saint-jacques-avroy.png"}] if s != "timbre" else []} if front == "carnet" else None,
        "reminder": reminder, "progress": progress, "selection": choice, "quartier": week, "until": soon(9), "nearby": near,
        "hidden": s in ("habitue", "objectif", "bon") and here and dhab and masque["jour"] == str(local(now()).date())}, {}


def post(path, raw, s):
    if path != "/api/comme-dhab/":
        return None
    form = dict(urllib.parse.parse_qsl(raw.decode(errors="replace")))
    said.append(form.get("action"))
    print("SUGGESTION", form.get("action"), flush=True)
    if form.get("action") in ("vue", "touche"):
        return 204, b"", {}
    masque["jour"] = None if form.get("action") == "annuler" else str(local(now()).date())
    return 200, {"hidden": bool(masque["jour"])}, {}


if __name__ == "__main__":  # la forme des réponses et ce qu'elles promettent, sans serveur ni réseau
    for k in ("WC_JOUR", "WC_TAMPON_IL_Y_A", "WC_BON_FINIT"):
        os.environ.pop(k, None)

    class Reel:
        cafes = [{"id": f"01{i}", "slug": s, "name": s, "photo": {"url": "x"}, "hours": [1], "status": "published", "badges": []}
                 for i, s in enumerate(["grain-liege", "mapa", "slow-now", "corta-coffee", "kito-cafe", "la-cafeiere", "balio-cafe", "darius-cafe", "le-peristyle", "tatily-cafe"])]
        page = lambda kind, slug, ids, meters=None: {"kind": kind, "slug": slug, "url": f"/fr/belgique/liege/{kind}/{slug}/", "label": slug, "tourMeters": meters, "sticker": None, "cafes": [{"id": f"01{i}"} for i in ids]}
        data = {"city": {"pages": [page("cafes", "brunch", (6, 3, 7, 0, 9)), page("quartier", "saint-jacques-avroy", (0, 1, 8), 785)]}}
    ask = lambda p, q, s, **k: get(Reel, p, q, s, **k)
    mine = lambda s, city="liege", **k: ask("/api/me/accueil/", "ville=" + city, s, **k)[1]
    slugs = {c["id"]: c["slug"] for c in Reel.cafes}

    # Trois villes, cinq pour `loin`
    names = lambda s: [c["slug"] for c in ask("/api/villes.json", "", s)[1]["cities"]]
    assert names("invite") == ["liege", "namur", "maastricht"] and names("loin") == names("invite") + ["port-exemple", "kissa-modele"]
    assert ask("/api/accueil/maastricht.json", "", "invite")[1]["selection"] is None and ask("/api/accueil/nulle.json", "", "invite")[0] == ask("/api/accueil/kissa-modele.json", "", "actif")[0] == 404
    assert [ask("/api/me/accueil/", "ville=liege" + e, s)[1]["front"] for e, s in (("", "actif"), ("", "habitue"), ("", "tampon"), ("&escale", "habitue"))] == ["magazine", "dhab", "carnet", "escale"]

    # Une adresse une seule fois ; la sélection annonce la page qu'elle ouvre
    for s in ("invite", "neuf", "actif", "habitue", "objectif", "bon", "mise", "tampon", "tamponbon", "timbre", "loin"):
        for v in villes(s):
            public = ask(f"/api/accueil/{v[0]}.json", "", s)[1]
            for b in [public] + ([] if s == "invite" else [mine(s, v[0]), ask("/api/me/accueil/", f"ville={v[0]}&escale", s)[1]]):
                top = [i["cafe"] for i in b["suggestion"].values()] if b.get("suggestion") else [pick(Reel, b["stamp"]["cafe"]["slug"])] if b.get("stamp") else [c["cafe"] for c in public["covers"]]
                choice, week, goal = b["selection"], b["quartier"], (b.get("reminder") or {}).get("cafe")
                shown = top + ([goal] if goal else []) + (choice["cafes"] if choice else []) + ([week["cafe"]] if week else [])
                assert len(set(shown)) == len(shown), (s, v[0], [slugs.get(i, i) for i in shown])
                assert v[0] != "liege" or choice and week, (s, "rubrique perdue")
                if choice and choice["url"]:
                    page = next(p for p in Reel.data["city"]["pages"] if p["url"] == choice["url"].split("?")[0])
                    order = lead([c for i in page["cafes"] for c in Reel.cafes if c["id"] == i["id"]], choice["url"])
                    assert choice["count"] == len(order) and choice["cafes"] == order[:2], (s, choice)
                json.dumps(b)

    # Les fuseaux : à 23 h 30 UTC un dimanche, New York est encore dimanche, Tokyo déjà lundi, dans la semaine suivante
    real, time.time = time.time, lambda: 1798414200  # 2026-12-27T23:30:00Z
    for slug, zone, day, issue in (("liege", BRUXELLES, "2026-12-28", 53), ("maastricht", "Europe/Amsterdam", "2026-12-28", 53), ("port-exemple", "America/New_York", "2026-12-27", 52), ("kissa-modele", "Asia/Tokyo", "2026-12-28", 53)):
        b = ask(f"/api/accueil/{slug}.json", "", "loin")[1]
        assert (b["city"]["timezone"], b["day"], b["issue"], mine("loin", slug)["day"]) == (zone, day, issue, day), (slug, b["day"], b["issue"])
        assert slug == "liege" or all(c["timezone"] == zone and ask(f"/api/cafes/{slug}/{c['slug']}.json", "", "loin")[1].get("timezone") == zone for c in ask("/api/cafes.json", "city=" + slug, "loin")[1]["cafes"])

    # Le tampon : deux heures, puis la page du jour ; son heure est celle de la ville
    dates.clear()
    b = mine("tampon")
    assert (b["stamp"]["time"], b["stamp"]["until"], b["reminder"]) == ("00:10", "2026-12-28T01:10:00.000Z", None) and mine("tamponbon")["reminder"]["kind"] == "bon"
    time.time = lambda: 1798414200 + 100 * 60
    assert mine("tampon")["front"] == "magazine"
    os.environ.update(WC_TAMPON_IL_Y_A="119", WC_BON_FINIT="30")
    dates.clear()
    b = mine("tampon")
    assert b["stamp"]["until"] == iso(now() + 60) and b["nearby"][0]["bon"] and b["nearby"][0]["ends"] == iso(now() + 30)
    time.time = lambda: 1798414200 + 101 * 60
    assert mine("tampon")["front"] == "magazine" and (mine("tampon")["nearby"][0]["bon"], mine("tampon")["nearby"][0]["saved"]) == (False, True)

    # Masquer jusqu'à demain, annuler ; le réglage permanent est autre chose
    say = lambda body: post("/api/comme-dhab/", body, "habitue")
    assert say(b"action=vue")[0] == say(b"action=touche")[0] == 204 and mine("habitue")["front"] == "dhab"
    assert say(b"")[1] == {"hidden": True} and (mine("habitue")["front"], mine("habitue")["suggestion"]) == ("magazine", None)
    assert say(b"action=annuler")[1] == {"hidden": False} and mine("habitue")["suggestion"] and mine("habitue", dhab=False)["front"] == "magazine"
    say(b"")
    time.time = lambda: 1798414200 + 86400
    assert mine("habitue")["front"] == "dhab", "le lendemain, elle revient"
    time.time = real
    print("ok")

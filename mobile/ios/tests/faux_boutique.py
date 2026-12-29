"""La Boutique du faux site : mêmes gardes, même ordre de refus et mêmes phrases que le vrai code (src/pages/api/shop/*.ts, src/domain/shop.ts,
src/auth/guards.ts, src/lib/voter.ts). Tout est inventé, codes compris ; l'état vit le temps du script.

    python3 mobile/ios/tests/faux_boutique.py     # les refus un par un, sans serveur

Scénarios en plus de ceux de faux-site.py : limite (429 à chaque écriture), epuise (le stock part entre la lecture et l'échange), depense
(le solde part entre-temps), retiree (l'offre n'est plus en vente), casse (l'écriture a lieu, puis 500), noir (de même, et
les relectures répondent 503), muet (l'écriture a lieu, sans
réponse), avant (rien n'a lieu, sans réponse).
"""
import re, time

ULID = re.compile(r"^[0-7][0-9A-HJKMNP-TV-Z]{25}$")
CAFES = {i: {"id": i, "slug": g, "name": n, "address": a, "citySlug": "liege"} for i, g, n, a in [
    ("01ESSAI00", "cafe-exemple", "Café Exemple", "Rue de l’Exemple 1"), ("01ESSAI02", "chez-personne", "Chez Personne", "Quai Imaginaire 12"),
    ("01ESSAI04", "le-cafe-invente", "Le Café Inventé", "Place Fictive 3")]}
P = "/brand/stickers/png/"
SERIE = [("premium-solo", "Solo", 75, "Un seul. Pour commencer.", None), ("premium-doppio", "Doppio", 150, "J’avais dit un seul café. Pas un seul shot.", "premium-solo"),
         ("premium-turbo", "Turbo", 300, "J’entends les couleurs.", "premium-doppio"), ("premium-terrasse", "En terrasse", 120, "Même quand il fait 8 degrés.", None),
         ("premium-oat-couture", "Oat Couture", 180, "Le supplément avoine, c’est du luxe.", None), ("premium-chevaliere", "La chevalière 999", 999, "Pour qui compte ses cafés.", None)]
RAYON = [("lait-avoine", "Lait d’avoine", 60, "20-lait-avoine"), ("pas-de-deca", "Pas de déca", 60, "41-pas-de-deca"), ("cafe-velo", "Café à vélo", 60, "33-cafe-velo"),
         ("moka", "Moka", 90, "16-moka"), ("flat-white", "Flat White", 90, "38-flat-white")]
PRICES = {s[0]: s[2] for s in SERIE + RAYON}
NAMES = {s[0]: s[1] for s in SERIE + RAYON}
REQUIRES = {s[0]: s[4] for s in SERIE if s[4]}
RULES = [(30, "Première visite confirmée sur place d’un café"), (10, "Nouvelle visite confirmée du même café, un autre jour"), (5, "Visite notée, sans confirmation, une fois par café"), (50, "Chaque sticker gagné")]


def day(n):
    return time.strftime("%Y-%m-%d", time.localtime(time.time() + n * 86400))


def french(d):
    months = "janvier février mars avril mai juin juillet août septembre octobre novembre décembre".split()
    return f"{int(d[8:])} {months[int(d[5:7]) - 1]} {d[:4]}"


def offer(i, cafe, title, price, stock, **more):
    return {"id": i, "cafe": CAFES[cafe], "title": title, "description": None, "price": price, "stock": stock, "lastDay": None, "validityDays": None, "cooldownDays": None, "once": False, "sticker": None, "live": True, **more}


def bon(i, offer_id, cafe, title, got, **more):
    return {"id": i, "offerId": offer_id, "title": title, "counter": False, "lastDay": None, "used": None, "again": None, "about": None, "got": got, "code": "TEST-CAFE", "cafe": CAFES[cafe], **more}


class Refus(Exception):
    pass


class Boutique:
    def __init__(self, purse=None):
        self.purse = {} if purse is None else purse  # le solde, partagé avec le reste du faux site
        self.balance, self.owned, self.hits = 370, {"premium-solo", "moka"}, {}
        self.offers = [
            offer("OFFRE-FILTRE", "01ESSAI00", "Un filtre offert", 130, 12, description="Le filtre du jour, au comptoir.", validityDays=30, cooldownDays=30),
            offer("OFFRE-COOKIE", "01ESSAI04", "Un cookie offert", 90, 8, lastDay=day(40)),
            offer("OFFRE-REMISE", "01ESSAI02", "−10% sur ta commande", 200, 3, description="Sur les boissons.", validityDays=30, once=True, sticker={"id": "partenaire-essai", "name": "Chez Personne", "art": "/media/essai/sticker.png"}),
            offer("OFFRE-TENU", "01ESSAI02", "Un latte offert", 150, 5, validityDays=30, cooldownDays=30),
            offer("OFFRE-PLUS-TARD", "01ESSAI00", "Un espresso offert", 100, 5, validityDays=30, cooldownDays=30),
            offer("OFFRE-PRISE", "01ESSAI04", "Une visite de l’atelier", 250, 5, once=True),
            offer("OFFRE-EPUISEE", "01ESSAI04", "Un sachet de grains", 300, 0),
            offer("OFFRE-CHERE", "01ESSAI00", "Un petit-déjeuner pour deux", 600, 4)]
        self.bons = [
            bon("01ESSABN000000000000000001", "OFFRE-TENU", "01ESSAI02", "Un latte offert", day(-6), lastDay=day(24), again=day(24)),
            bon("01ESSABN000000000000000002", "OFFRE-COOKIE", "01ESSAI04", "Un cookie offert", day(-2), counter=True, code="ESSAI5", lastDay=day(40), about="Au choix dans la vitrine."),
            bon("01ESSABN000000000000000003", "OFFRE-PLUS-TARD", "01ESSAI00", "Un espresso offert", day(-12), used=day(-4), again=day(18)),
            bon("01ESSABN000000000000000004", "OFFRE-PRISE", "01ESSAI04", "Une visite de l’atelier", day(-50), lastDay=day(-20))]

    # Lire (src/domain/me.ts)

    @property
    def balance(self):
        return self.purse["woffees"]

    @balance.setter
    def balance(self, n):
        self.purse["woffees"] = n

    def state(self, b):
        return "used" if b["used"] else "expired" if b["lastDay"] and b["lastDay"] < day(0) else "active"

    def line(self, b):
        return {"id": b["id"], "offerId": b["offerId"], "title": b["title"], "state": self.state(b), "counter": b["counter"], "lastDay": b["lastDay"], "usedOn": b["used"], "cafe": b["cafe"], "url": f"/fr/passport/portefeuille/#bon-{b['id']}"}

    def detail(self, i):
        b = next((b for b in self.bons if b["id"] == i), None)
        return {"bon": b and {**self.line(b), "description": b["about"], "gotOn": b["got"], "code": b["code"] if self.state(b) == "active" else None}}

    def cafe_bon(self, cafe):
        mine = sorted((b for b in self.bons if b["cafe"]["id"] == cafe and self.state(b) == "active"), key=lambda b: (b["lastDay"] or "9", b["got"]))
        return {"count": len(mine), "bon": self.line(mine[0]) if mine else None}

    def again(self, o):
        """retakeAt : « never », une date, ou None."""
        mine = [b for b in self.bons if b["offerId"] == o["id"]]
        if o["once"] and mine:
            return "never"
        last = max((b["again"] or "" for b in mine), default="")
        return None if last <= day(0) else "never" if o["lastDay"] and last > o["lastDay"] else last

    def offer_view(self, o, guest):
        limited = o["once"] or o["cooldownDays"] is not None
        held = [] if guest else [b["id"] for b in self.bons if b["offerId"] == o["id"] and self.state(b) == "active"]
        again = None if guest or (limited and held) else self.again(o)
        missing = 0 if guest else max(0, o["price"] - self.balance)
        state = "held" if limited and held else "once_done" if again == "never" else "later" if again else "sold_out" if o["stock"] <= 0 else "missing" if missing else "guest" if guest else "available"
        gift = o["sticker"] and {"name": o["sticker"]["name"], "art": o["sticker"]["art"], "owned": not guest and o["sticker"]["id"] in self.owned}
        return {**{k: v for k, v in o.items() if k != "live"}, "sticker": gift, "state": state, "missing": missing, "againOn": again if again != "never" else None, "bons": held}

    def sticker_view(self, i, name, price, line, art, guest):
        need, own = REQUIRES.get(i), set() if guest else self.owned
        missing = 0 if guest else max(0, price - self.balance)
        state = "owned" if i in own else "locked" if need and need not in own else "guest" if guest else "missing" if missing else "available"
        return {"id": i, "name": name, "line": line, "price": price, "art": art, "requires": NAMES[need] if need else None, "state": state, "missing": missing}

    def shop(self, guest=False, new=False):
        bons = [] if guest or new else [self.line(b) for b in reversed(self.bons)]
        return {"signedIn": not guest, "woffees": None if guest else self.balance, "rules": [{"woffees": n, "label": t} for n, t in RULES],
                "firstStamp": {"woffees": 130, "line": "Ton premier tampon confirmé sur place rapporte 130\u00a0woffees, les points de la maison."},
                "rulesNote": "Un café rapporte au plus une fois par jour. Un « j’aime » ne rapporte rien. Supprimer une visite ou un avis annule ses woffees.",
                "bons": [b for b in bons if b["state"] == "active"] + [b for b in bons if b["state"] != "active"],
                "sections": [{"id": "serie", "title": "Série du mois", "intro": "Mauvaises habitudes, douze stickers. Solo, Doppio et Turbo s’obtiennent l’un après l’autre, et tu les gardes tous.", "items": [self.sticker_view(i, n, p, l, f"{P}premium/{i}.png", guest) for i, n, p, l, _ in SERIE]},
                             {"id": "stickers", "title": "Stickers", "intro": "Ils se voient sur ton profil public et ne comptent pas pour le classement.", "items": [self.sticker_view(i, n, p, None, f"{P}{f}.png", guest) for i, n, p, f in RAYON]}],
                "offers": sorted((self.offer_view(o, guest) for o in self.offers if o["live"]), key=lambda o: o["price"])}

    # Écrire. Rend (statut, corps) ; un corps texte n'est pas du JSON, comme sur le site.

    def post(self, route, form, s="membre"):
        """requireUser, puis la limite, puis le champ requis, puis la règle : dans cet ordre."""
        if s == "invite":
            return 401, "Connexion requise"
        if s in ("panne", "indispo"):
            return 503, {"error": "indisponible"}  # session illisible : requireUser, avant toute écriture
        now, top = time.time(), 30 if route == "used" else 10
        self.hits[route] = [t for t in self.hits.get(route, []) if now - t < 60] + [now]
        if s == "limite" or len(self.hits[route]) > top:
            return 429, "Trop de requêtes"
        field = {"redeem": "offerId", "sticker": "stickerId", "used": "bon"}[route]
        if not form.get(field):
            return 400, field + " requis"
        try:
            return 200, getattr(self, "do_" + route)(form, s)
        except Refus as e:
            return e.args[0], {"error": e.args[1]}

    def do_redeem(self, form, s):
        o, key = next((o for o in self.offers if o["id"] == form["offerId"]), None), form.get("key", "")
        if o and s == "epuise":
            o["stock"] = 0
        if o and s == "retiree":
            o["live"] = False
        if s == "depense":
            self.balance = 0
        i = key if ULID.match(key) else "01ESSABN%018d" % len(self.bons)
        known = next((b for b in self.bons if b["id"] == i), None)
        mine = [b for b in self.bons if o and b["offerId"] == o["id"]]
        limited = o and (o["once"] or o["cooldownDays"] is not None)
        active, again = any(self.state(b) == "active" for b in mine), o and self.again(o)
        if not known and o and o["live"] and o["stock"] > 0 and self.balance >= o["price"] and not (limited and (active or again)):
            fresh = o["sticker"] and o["sticker"]["id"] not in self.owned
            known = bon(i, o["id"], o["cafe"]["id"], o["title"], day(0), about=o["description"], lastDay=day(o["validityDays"] - 1) if o["validityDays"] else o["lastDay"], again=day(o["cooldownDays"]) if o["cooldownDays"] and not o["once"] else None, gift=o["sticker"]["id"] if fresh else None)
            self.bons.append(known)
            self.balance -= o["price"]
            o["stock"] -= 1
            if fresh:
                self.owned.add(o["sticker"]["id"])
        if known and o and known["offerId"] == o["id"]:  # renvoyé avec la même clé : le même bon, sans second débit
            return {"id": i, "code": known["code"], "balance": self.balance, "sticker": known.get("gift")}
        if not o or not o["live"]:
            raise Refus(404, "Offre indisponible.")
        if limited and active:
            raise Refus(409, "Tu as déjà un bon à utiliser pour cette offre.")
        if limited and again:
            raise Refus(409, "Tu as déjà pris cette offre." if again == "never" else f"Disponible à nouveau le {french(again)}.")
        if o["stock"] <= 0:
            raise Refus(409, "Stock épuisé.")
        raise Refus(422, "Solde de woffees insuffisant.")

    def do_sticker(self, form, s):
        i = form["stickerId"]
        if i not in PRICES:
            raise Refus(404, "Sticker indisponible.")
        if s == "depense":
            self.balance = 0
        need = REQUIRES.get(i)
        if i in self.owned:
            raise Refus(409, "Ce sticker est déjà dans ta collection.")
        if need and need not in self.owned:
            raise Refus(409, f"Obtiens d’abord {NAMES[need]}.")
        if self.balance < PRICES[i]:
            raise Refus(422, "Solde de woffees insuffisant.")
        self.balance -= PRICES[i]
        self.owned.add(i)
        return {"stickerId": i, "price": PRICES[i], "balance": self.balance}

    def do_used(self, form, s):
        b = next((b for b in self.bons if b["id"] == form["bon"]), None)
        if not b:
            raise Refus(404, "Bon introuvable.")
        if not b["counter"]:
            raise Refus(403, "C’est le café qui valide ce bon, avec son code.")
        if self.state(b) == "expired":
            raise Refus(409, "Bon expiré.")
        b["used"] = b["used"] or day(0)
        return {"id": b["id"], "usedAt": b["used"] + "T10:00:00.000Z"}


if __name__ == "__main__":
    K, K2 = "01KDJ0000000000000000000AA", "01KDJ0000000000000000000AB"
    b = Boutique()

    def expect(route, form, status, error=None, s="membre"):
        got = b.post(route, form, s)
        assert got[0] == status and (error is None or got[1] == {"error": error}), (route, form, s, got)
        b.hits = {}
        return got[1]

    for route, form in (("redeem", {"offerId": "OFFRE-FILTRE", "key": K}), ("sticker", {"stickerId": "premium-doppio"}), ("used", {"bon": b.bons[1]["id"]})):
        assert expect(route, form, 401, s="invite") == "Connexion requise"
        expect(route, form, 503, "indisponible", "panne")
        assert expect(route, form, 429, s="limite") == "Trop de requêtes"
        assert expect(route, {}, 400).endswith(" requis")
    assert b.balance == 370 and len(b.bons) == 4, "aucun refus n'a rien écrit"
    expect("redeem", {"offerId": "INCONNUE"}, 404, "Offre indisponible.")
    expect("redeem", {"offerId": "OFFRE-TENU", "key": K}, 409, "Tu as déjà un bon à utiliser pour cette offre.")
    expect("redeem", {"offerId": "OFFRE-PRISE", "key": K}, 409, "Tu as déjà pris cette offre.")
    assert expect("redeem", {"offerId": "OFFRE-PLUS-TARD", "key": K}, 409)["error"].startswith("Disponible à nouveau le ")
    expect("redeem", {"offerId": "OFFRE-EPUISEE", "key": K}, 409, "Stock épuisé.")
    expect("redeem", {"offerId": "OFFRE-CHERE", "key": K}, 422, "Solde de woffees insuffisant.")
    first = expect("redeem", {"offerId": "OFFRE-FILTRE", "key": K}, 200)
    assert first == expect("redeem", {"offerId": "OFFRE-FILTRE", "key": K}, 200) and b.balance == 240 and first["id"] == K, "la même clé ne débite qu'une fois"
    expect("redeem", {"offerId": "OFFRE-FILTRE", "key": K2}, 409, "Tu as déjà un bon à utiliser pour cette offre.")
    expect("sticker", {"stickerId": "constructor"}, 404, "Sticker indisponible.")
    expect("sticker", {"stickerId": "premium-solo"}, 409, "Ce sticker est déjà dans ta collection.")
    expect("sticker", {"stickerId": "premium-turbo"}, 409, "Obtiens d’abord Doppio.")
    expect("sticker", {"stickerId": "premium-chevaliere"}, 422, "Solde de woffees insuffisant.")
    assert expect("sticker", {"stickerId": "premium-doppio"}, 200) == {"stickerId": "premium-doppio", "price": 150, "balance": 90}
    expect("used", {"bon": "ailleurs"}, 404, "Bon introuvable.")
    expect("used", {"bon": b.bons[0]["id"]}, 403, "C’est le café qui valide ce bon, avec son code.")
    b.bons[3]["counter"] = True
    expect("used", {"bon": b.bons[3]["id"]}, 409, "Bon expiré.")
    assert expect("used", {"bon": b.bons[1]["id"]}, 200) == expect("used", {"bon": b.bons[1]["id"]}, 200) and b.detail(b.bons[1]["id"])["bon"]["code"] is None
    assert "TEST-CAFE" not in str(b.shop()) and b.shop(guest=True)["bons"] == [] and {o["state"] for o in b.shop(guest=True)["offers"]} == {"guest", "sold_out"}
    print("fausse boutique : ok")

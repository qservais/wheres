"""« Vraies photos », dans le faux site (faux-site.py) : les mêmes membres fictifs, dans les vrais cafés du guide public.

    python3 mobile/ios/tests/faux-site.py 8765 actif --vraies-photos
    python3 mobile/ios/tests/faux_reel.py          # les variantes et la forme des réponses, sans serveur

Rien ne change sans `--vraies-photos`. Avec : la liste, les fiches, la ville, les photos et les stickers PUBLICS viennent de wheres.coffee (lecture seule, sans
session) ; passages, stickers gagnés, offres, bons, amis et avis restent inventés. Une capture qui montre une offre ou un avis ne se publie donc pas : le café,
lui, est vrai. Les vrais avis et habitués sont retirés avant d'écrire sur le disque.

Variantes : invite, neuf (rien), actif (défaut, 12 cafés), unseul (un sticker, aucun passage), villefinie (toute la sélection), pleine (tout ce qui se gagne et se
vend), villes (actif, avec deux villes inventées en plus de Liège), horsligne (aucune réponse). Les autres scénarios (panne, muet, attente…) jouent sur le membre actif.
Options : `--cache <dossier>` (défaut ~/.cache/wheres-recette, jamais dans le dépôt), `--rafraichir` (relire maintenant, sinon toutes les 6 h),
`--chemins-du-site` (photos relatives, comme le contrat ; sinon elles passent par ce serveur et son cache. Les dessins de /brand/ restent toujours relatifs :
l'app reconnaît un sticker à son chemin, pour sa taille et sa découpe, et le lit donc sur le site, sans session), `--focaux` (ajoute `focal` aux photos : l'API ne le
donne PAS, à ne pas supposer dans l'app ; toujours lisible à /recette/reperes.json, avec les cafés utiles à un script), `--sans-fichier` (ignore le fichier `scenario`).
"""
import concurrent.futures, hashlib, json, os, pathlib, re, subprocess, sys, time, unicodedata
import faux_passeport as fp

SITE = "https://wheres.coffee"
REPO = pathlib.Path(__file__).resolve().parents[3]
KINDS = {"neuf": "neuf", "unseul": "unseul", "villefinie": "villefinie", "pleine": "pleine"}
PURSE = {"neuf": 0, "unseul": 0, "actif": 370, "villefinie": 1240, "pleine": 2600}
# Variante `villes` : (slug, nom, cafés visités, premier jour, timbre). Inventé : ni le journal ni le guide ne les connaissent, seule la page « Mes villes » les montre.
AILLEURS = [("bruxelles", "Bruxelles", 5, "2026-11-07", "brussels"), ("namur", "Namur", 2, "2026-12-05", "namur")]

# Les six cafés inventés des autres modules, et le vrai qui prend leur place : chaque réponse est traduite en sortant, chaque demande en entrant.
ROLES = [("01ESSAI00", "cafe-exemple", ["Café Exemple (Modèle)", "Café Exemple"], ["Rue de l’Exemple 1"], "grain-liege"),  # le seul point focal posé au 28/12/2026
         ("01ESSAI01", "comptoir-fictif", ["Comptoir Fictif"], [], "kito-cafe"),
         ("01ESSAI02", "chez-personne", ["Chez Personne"], ["Quai Imaginaire 12", "Place Inventée 2"], "the-coffee-liege-yosh-club"),  # le café partenaire
         ("01ESSAI03", "tasse-imaginaire", ["Tasse Imaginaire"], [], "mapa"),
         ("01ESSAI04", "le-cafe-invente", ["Le Café Inventé"], ["Place Fictive 3"], "le-peristyle"),
         ("01ESSAI05", "filtre-et-fiction", ["Filtre et Fiction"], [], "slow-now")]
TO_VISIT = ("01ESSAI00", "01ESSAI02", "01ESSAI04")  # « À visiter » dans faux-site.py : le membre actif n'y est pas encore passé

# Les règles publiques de src/domain/badges.ts (v3) et leurs dessins (src/lib/stickers.ts). Aucun secret ici, ni ailleurs dans ce mode.
P = "/brand/stickers/png/"
THEMES = {"torrefaction": ("Torréfacteurs", "23-torrefie"), "brunch": ("Brunch", "19-brunch"), "matcha": ("Matcha", "18-matcha-club"), "filtre": ("Filtre", "17-bons-filtres")}
DISTRICTS = {"outremeuse": "07-outremeuse", "hors-chateau-marche": "08-hors-chateau", "centre-carre": "09-centre-liege",
             **{k: "quartiers/" + k for k in ("saint-jacques-avroy", "saint-paul-cathedrale", "centre", "guillemins", "belle-ile", "longdoz-mediacite")}}
SCOUTS = [("coup-de-pouce", "Coup de pouce", "Ta première proposition validée.", 1), ("oeil-de-lynx", "Œil de lynx", "5 corrections publiées.", 5), ("a-la-bonne-heure", "À la bonne heure", "5 corrections d’horaires publiées.", 5),
          ("denicheur-de-pepites", "Dénicheur de pépites", "Un café que tu as proposé rejoint le guide.", 1), ("paparazzi", "Paparazzi", "5 photos publiées.", 5), ("guide-du-coin", "Guide du coin", "15 propositions validées.", 15),
          ("eclaireur", "Éclaireur", "30 propositions validées.", 30), ("la-redaction", "La rédaction", "100 propositions validées. Un titre pour rire : il ne donne aucun droit.", 100)]
FAMILIES = ["ville", "quartier", "theme", "voyage", "habitudes", "avis", "bienvenue"]  # REACH_FAMILY_ORDER
CITY, EXPLORE = "/fr/belgique/liege/", "/fr/explore/"
IMAGE = re.compile(r"/(?:media/cafes/[0-9A-Za-z-]+|brand(?:/[a-z0-9-]+)+)/[A-Za-z0-9._-]+\.(webp|png|jpg|svg)")
TYPES = {"webp": "image/webp", "png": "image/png", "jpg": "image/jpeg", "svg": "image/svg+xml"}


def quartier_slug(name):
    s = re.sub(r"[^a-z0-9]+", "-", "".join(c for c in unicodedata.normalize("NFD", name.lower()) if not unicodedata.combining(c))).strip("-")
    return "centre-carre" if s == "le-carre" else s


def fetch(path):
    """Une lecture publique, sans cookie. curl plutôt qu'urllib : il connaît les certificats du Mac et le proxy du conteneur. None : pas de réponse."""
    got = subprocess.run(["curl", "-fsS", "-m", "30", "--retry", "2", "--proto", "=https", "-A", "recette-locale", SITE + path], capture_output=True)
    return got.stdout if got.returncode == 0 else None


def write(file, data):
    file.parent.mkdir(parents=True, exist_ok=True)
    part = file.with_name(f"{file.name}.{os.getpid()}.{time.monotonic_ns()}")
    part.write_bytes(data)
    part.replace(file)  # deux demandes en même temps ne laissent jamais un fichier à moitié écrit


def anonymous(detail):
    """Une vraie fiche sans les vrais membres."""
    detail["cafe"].update(regulars={"crown": None, "rows": []}, reviews={"liked": [], "items": []})
    return detail


def read_site():
    raw = fetch("/api/cafes.json")
    if not raw:
        return None
    cafes = json.loads(raw)["cafes"]
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        details = dict(zip([c["slug"] for c in cafes], pool.map(lambda c: fetch(f"/api/cafes/{c['citySlug']}/{c['slug']}.json"), cafes)))
    page, city = (fetch(CITY) or b"").decode(), fetch("/api/cities/liege.json")
    focals = {}
    for img in re.findall(r"<img[^>]*object-position[^>]*>", page):  # les couvertures du guide ; celles d'une galerie ne se lisent que sur chaque fiche
        src, at = re.search(r'src="(/media/[^"?]+)', img), re.search(r"object-position: (\d+)% (\d+)%", img)
        if src and at:
            focals[re.sub(r"\.w\d+\.webp$", ".webp", src[1])] = {"x": int(at[1]) / 100, "y": int(at[2]) / 100}
    return {"at": time.time(), "cafes": cafes, "details": {k: anonymous(json.loads(v)) for k, v in details.items() if v}, "city": city and json.loads(city), "focals": focals}


class Reel:
    @classmethod
    def ask(cls, argv):
        """Lit ses options et les retire d'`argv` : le port et le scénario restent à leur place. None sans `--vraies-photos`."""
        flag = lambda name: name in argv and (argv.remove(name) or True)
        folder = None
        if "--cache" in argv:
            i = argv.index("--cache")
            folder = argv[i + 1] if len(argv) > i + 1 else sys.exit("--cache : quel dossier ?")
            del argv[i:i + 2]
        asked = {k: flag("--" + k) for k in ("vraies-photos", "rafraichir", "chemins-du-site", "focaux", "sans-fichier")}
        if not asked["vraies-photos"]:
            return None
        return cls(folder, int(argv[1]) if len(argv) > 1 else 8765, asked)

    def __init__(self, folder=None, port=8765, asked={}):
        self.texts = {}  # les pages de texte déjà lues
        self.folder = pathlib.Path(folder or os.environ.get("WC_RECETTE_CACHE") or "~/.cache/wheres-recette").expanduser().resolve()
        if REPO == self.folder or REPO in self.folder.parents:
            sys.exit(f"Le cache des photos ne va pas dans le dépôt : {self.folder}")
        kept, file = None, self.folder / "guide.json"
        if file.exists():
            kept = json.loads(file.read_bytes())
        if not kept or asked.get("rafraichir") or time.time() - kept["at"] > 6 * 3600:
            fresh = read_site()
            if fresh:
                lost = [c["slug"] for c in fresh["cafes"] if c["slug"] not in fresh["details"]]
                if lost or not fresh["city"]:  # une lecture a manqué : ce qu'on avait la remplace, et on relit dans la demi-heure plutôt que dans six heures
                    fresh["details"].update({s: d for s, d in (kept or {"details": {}})["details"].items() if s in lost})
                    fresh["city"] = fresh["city"] or (kept or {}).get("city")
                    fresh["at"] -= 5.5 * 3600
                    print("guide incomplet :", ", ".join(s for s in lost if s not in fresh["details"]) or "complété par la lecture d'avant", file=sys.stderr, flush=True)
                write(file, json.dumps(fresh, ensure_ascii=False).encode())
            elif not kept:
                sys.exit("wheres.coffee ne répond pas, et aucun guide n'est gardé : rien à montrer.")
            kept = fresh or kept
        self.data, self.no_file = kept, bool(asked.get("sans-fichier"))
        self.images = None if asked.get("chemins-du-site") else f"http://127.0.0.1:{port}"
        self.cafes, self.focals = kept["cafes"], kept["focals"]
        if asked.get("focaux"):
            for p in [c["photo"] for c in self.cafes] + [p for d in kept["details"].values() for p in d["cafe"]["photos"]]:
                if p:
                    p["focal"] = self.focals.get(p["url"].split("?")[0])
        self.cast()
        self.kind, self.scene, self.shop, self.base = None, None, None, {}
        # Le Passeport d'ici prend ces cafés et ces passages (faux_passeport.py).
        fp.monde = self
        fp.CAFES[:] = [(c["key"], c["slug"], c["name"], c["quartier"]) for c in self.cafes]

    def cast(self):
        """Un vrai café par rôle : celui qu'on préfère, sinon le premier libre."""
        left, out, words = {c["slug"]: c for c in self.cafes}, {}, {}
        for c in self.cafes:
            c["key"] = c["id"]
        want = {r[4] for r in ROLES}
        for key, slug, names, addresses, wish in ROLES:
            c = left.pop(wish, None) or left.pop(next(s for s in left if s not in want))
            c["key"] = key
            out[c["id"]] = key
            short = re.sub(r"\s*\([^()]+\)\s*$", "", c["name"])
            words.update({key: c["id"], slug: c["slug"], names[0]: c["name"], names[-1]: short if len(names) > 1 else c["name"], **{a: c["address"] for a in addresses}})
        self.words, self.roles, self.by = words, out, {c["key"]: c for c in self.cafes}
        self.out_re = re.compile("|".join(re.escape(w) for w in sorted(words, key=len, reverse=True)))
        self.in_re = re.compile("|".join(out))

    # À la frontière

    def enter(self, text):
        """Une adresse ou un corps reçus : les vrais identifiants redeviennent ceux d'ici."""
        if isinstance(text, bytes):
            return re.sub(self.in_re.pattern.encode(), lambda m: self.roles[m[0].decode()].encode(), text)
        if text.startswith("/media/"):
            return text  # le dossier d'une photo porte le vrai identifiant
        text = self.in_re.sub(lambda m: self.roles[m[0]], text)
        return text.replace("cafe=" + self.by["01ESSAI00"]["slug"], "cafe=cafe-exemple") if text.startswith("/api/gestion/") else text

    def leave(self, value):
        """Une réponse qui part : l'inverse, et les photos par ce serveur. Pas les dessins : l'app cherche « /brand/stickers/… » (StickerFit, StickerBook)."""
        if isinstance(value, dict):
            return {self.leave(k): self.leave(v) for k, v in value.items() if k != "key"}
        if isinstance(value, list):
            return [self.leave(v) for v in value]
        if not isinstance(value, str):
            return value
        if self.images and value.startswith("/media/"):
            return self.images + value
        return self.out_re.sub(lambda m: self.words[m[0]], value)

    def play(self, scene):
        """La variante demandée. Une autre qu'avant : ce que les gestes avaient changé s'oublie."""
        self.scene, kind = scene, KINDS.get(scene, "actif")
        if kind == self.kind:
            return
        self.kind = kind
        fp.state.update(asked=0, won=False, woffees=PURSE[kind])
        for kept in (fp.edits, fp.gone, fp.added, fp.today):
            kept.clear()
        if self.shop:
            from faux_boutique import NAMES
            self.shop.owned.clear()
            self.shop.owned.update({"actif": {"premium-solo", "moka"}, "villefinie": {"premium-solo"}, "pleine": {*NAMES, "partenaire-yosh-club"}}.get(kind, ()))

    def dress(self, shop):
        """La Boutique : le sticker du café partenaire est le vrai."""
        self.shop = shop
        for o in shop.offers:
            if o["sticker"]:
                o["sticker"] = {"id": "partenaire-yosh-club", "name": "Yosh Club", "art": P + "partenaires/sticker-yoshclub.png"}

    # Le membre

    def visits(self):
        """Ses passages, du plus récent au plus ancien ; la variante décide des cafés."""
        if self.kind in ("neuf", "unseul"):
            return []
        if self.kind not in self.base:
            full = self.kind != "actif"
            mine = list(range(len(self.cafes))) if full else self.twelve()
            days = [mine[0] if i % 4 == 0 else mine[1 + (i - i // 4 - 1) % (len(mine) - 1)] for i in range(len(mine) * 4 // 3 + 4 if full else 28)]
            rows = []
            for i, n in enumerate(days):
                rows.append(self.visit(i, n, fp.day(2 + int(i * (1.3 if full else 2.5))), "declared" if not full and i % 5 == 3 else "confirmed"))
            if not full:
                rows += [self.visit(len(rows), mine[3], "2026-08", "souvenir"), self.visit(len(rows) + 1, mine[5], None, "souvenir")]
            self.base[self.kind] = rows
        return self.base[self.kind]

    def visit(self, i, n, day, status):
        return {"id": f"01DEMO{i:02d}", "day": day, "status": status, "drink": fp.DRINKS[i % 5] if status != "souvenir" else None, "cafe": fp.place(n),
                "note": "En terrasse, avec un livre. La table du fond est la bonne." if i == 0 else None, "photo": f"/api/visits/01DEMO{i:02d}/photo/" if i in (1, 6, 9) and status != "souvenir" else None}

    def twelve(self):
        """Douze cafés, sept quartiers : un fini, un à un café près, les autres commencés."""
        free = [n for n, c in enumerate(self.cafes) if c["key"] not in TO_VISIT]
        out = []
        for want, many in (("guillemins", 2), ("outremeuse", 1), ("longdoz-mediacite", 1), ("centre-carre", 2), ("centre", 2), ("hors-chateau-marche", 2), ("saint-paul-cathedrale", 2)):
            out += [n for n in free if quartier_slug(self.cafes[n]["quartier"] or "") == want][:many]
        return (out + [n for n in free if n not in out])[:12]

    def progress(self, visits):
        """Chaque sticker public que le guide permet : [id, nom, règle, famille, dessin, fait, cible, adresse]. Les règles et leur ordre : evaluateBadges.
        La sélection de référence n'est pas publique : ici, tous les cafés listés."""
        seen = {v["cafe"]["id"] for v in visits}
        sure = [v for v in visits if v["status"] == "confirmed"]
        there, times = {v["cafe"]["id"] for v in sure}, {}
        for v in sure:
            times[v["cafe"]["id"]] = times.get(v["cafe"]["id"], 0) + 1
        mine, everything = [self.by[i] for i in seen if i in self.by], self.kind == "pleine"
        weekend = {v["cafe"]["id"] for v in sure if v["day"] and time.strptime(v["day"], "%Y-%m-%d").tm_wday > 4}
        city = CITY + "?nonvisites=1#toutes"
        out = [("bonjour-cafe", "Bonjour café", "Bienvenue dans Where’s Coffee.", "bienvenue", "48-bonjour-cafe", int(self.kind != "neuf"), 1, EXPLORE),
               ("first-sip", "First Sip", "Ton premier café au passeport. Le début des ennuis.", "voyage", "01-first-sip", len(seen), 1, EXPLORE),
               ("premier-tampon", "Premier tampon", "Ta première visite confirmée sur place.", "bienvenue", "36-premier-tampon", len(there), 1, EXPLORE),
               ("jy-retourne", "J’y retourne !", "3 cafés où tu es revenu, visites confirmées à des jours différents.", "habitudes", "15-jy-retourne", sum(n > 1 for n in times.values()), 3, EXPLORE),
               ("cafe-prefere", "Mon café préféré", "5 visites confirmées du même café, 5 jours différents.", "habitudes", "45-cafe-prefere", max(times.values(), default=0), 5, EXPLORE),
               ("rebonjour", "Rebonjour !", "Tu repasses ? Deux tampons au même café le même jour, espacés d’au moins 2 h.", "habitudes", "49-rebonjour", int(everything), 1, EXPLORE),
               ("tour-liege", "Tour de Liège", "Des cafés dans 5 quartiers de Liège.", "voyage", "31-tour-liege", len({c["quartier"] for c in mine if c["quartier"]}), 5, city),
               ("hors-sentiers", "Hors des sentiers", "5 cafés de Liège hors du Centre et du Carré.", "voyage", "30-hors-sentiers", sum(bool(c["quartier"]) and c["quartier"] not in ("Centre", "Le Carré") for c in mine), 5, city),
               ("weekend-cafe", "Weekend café", "5 cafés confirmés sur place un samedi ou un dimanche.", "habitudes", "28-weekend-cafe", len(weekend), 5, EXPLORE),
               ("specialite", "Café de spécialité", "10 cafés de spécialité différents.", "habitudes", "46-specialite", sum("specialty" in c["tags"] for c in mine), 10, EXPLORE + "?tag=specialty&nonvisites=1"),
               ("grand-bonheur", "Petit café grand bonheur", "Ton premier avis publié.", "avis", "43-grand-bonheur", int(everything), 1, EXPLORE),
               ("one-more", "One More Coffee?", "10 avis publiés sur 10 cafés.", "avis", "24-one-more", 10 * everything, 10, EXPLORE)]
        out += [(i, n, d, "eclaireurs", "eclaireurs/" + i, t * everything, t, EXPLORE) for i, n, d, t in SCOUTS]
        all, last = len(self.cafes), 0
        for kind, name, art, target in (("bronze", "Bronze", "02-bronze-5", 5), ("argent", "Argent", "03-silver-10", 10), ("or", "Or", "04-half-city", (all + 1) // 2)):
            if last < target < all:
                last = target
                out.append((f"{kind}:liege", f"Liège · {name}", f"{target} cafés de Liège.", "ville", art, len(seen), target, city))
        out.append(("local-legend:liege", "Liège · Local Legend", f"Les {all} cafés de Liège, visites confirmées sur place.", "ville", "05-local-legend", len(there), all, city))
        groups = {}
        for c in self.cafes:
            if c["quartier"]:
                q = quartier_slug(c["quartier"])
                groups.setdefault(f"quartier:liege:{q}", (c["quartier"], f"Tous les cafés du quartier {c['quartier']}.", "quartier", DISTRICTS.get(q), CITY + "?q=" + c["quartier"].replace("/", "%2F").replace(" ", "+") + "&nonvisites=1#toutes", []))[5].append(c["key"])
            for tag in (t for t in c["tags"] if t in THEMES):
                name, art = THEMES[tag]
                groups.setdefault(f"theme:liege:{tag}", (name, f"Toutes les adresses « {name} » de Liège.", "theme", art, CITY + f"?tag={tag}&nonvisites=1#toutes", []))[5].append(c["key"])
        groups = {i: g for i, g in groups.items() if len(g[5]) > 1}
        out += [(i, name, text, family, art, len(seen & set(ids)), len(ids), href) for i, (name, text, family, art, href, ids) in groups.items()]
        districts = [r for r in out if r[3] == "quartier"]
        if districts:
            out.append(("carnet-complet:liege", "Liège · Carnet complet", "Tous les stickers de quartier de Liège.", "ville", "35-carnet-complet", sum(r[5] >= r[6] for r in districts), len(districts), city))
        return [(i, n, d, f, a and P + a + ".png", min(now, t), t, href) for i, n, d, f, a, now, t, href in out]

    def held(self):
        """Ses stickers, le dernier gagné d'abord : chacun à la date du passage qui l'a fait gagner. `seen` : aucun n'est à révéler ici."""
        visits = fp.visits()
        dated = sorted((v for v in visits if v["day"] and len(v["day"]) == 10), key=lambda v: v["day"])
        dates, first = {}, dated[0]["day"] if dated else "2026-10-16"
        for i in range(len(dated) + 1):
            for r in self.progress(dated[:i]):
                if r[5] >= r[6]:
                    dates.setdefault(r[0], dated[i - 1]["day"] if i else first)
        waiting = self.pending()
        rows = [fp.won(r[0], r[1], r[2], r[3], "", dates.get(r[0], first)) | {"art": r[4]} for r in self.progress(visits) if r[5] >= r[6] and not (waiting and r[0] == fp.NEW["id"])]
        return sorted(rows + self.bought(), key=lambda s: s["awardedOn"], reverse=True)

    def bought(self):
        """Ceux de la Boutique, sous l'identifiant que le site leur donne : `boutique:<id>`, partenaires compris."""
        from faux_boutique import SERIE, RAYON
        if not self.shop or self.kind in ("neuf", "unseul"):
            return []
        known = [(i, n, line, "premium/" + i) for i, n, _, line, _ in SERIE] + [(i, n, "Échangé contre des woffees à la boutique.", f) for i, n, _, f in RAYON]
        known.append(("partenaire-yosh-club", "Yosh Club", "Sticker exclusif de ce café partenaire. Il reste dans ta collection.", "partenaires/sticker-yoshclub"))
        return [fp.won("boutique:" + i, n, line, "boutique", art, "2026-12-18") for i, n, line, art in known if i in self.shop.owned]

    def pending(self):
        return self.scene in ("attente", "perdu", "limite") and not fp.state["won"]

    def stamped(self, cafe, before, status):
        """Ce qu'un nouveau tampon rapporte : (lignes du ticket, stickers, contexte). `before` : ce qu'il tenait avant."""
        earlier = [v for v in fp.visits() if v["cafe"]["id"] == cafe and v["id"] != "01DEMOVISITE"]
        new, count = [s for s in self.held() if s["id"] not in before], len({v["cafe"]["id"] for v in fp.visits()})
        if status == "confirmed":
            again = any(v["status"] == "confirmed" for v in earlier)
            lines = [{"label": "Nouvelle visite confirmée du même café" if again else "Nouveau café confirmé sur place", "amount": 10 if again else 30}]
        else:
            lines = [] if earlier else [{"label": "Visite notée", "amount": 5}]
        lines += [{"label": "Sticker " + s["name"], "amount": 50} for s in new if s["family"] != "eclaireurs"]
        fp.state["woffees"] += sum(l["amount"] for l in lines)
        return lines, [s["id"] for s in new], [] if earlier else ["Liège entre dans ton passeport." if count == 1 else f"Ton {count}e café à Liège."]

    def passport(self):
        visits, held = fp.visits(), self.held()
        rows, have, cafes = self.progress(visits), {s["id"] for s in held}, len({v["cafe"]["id"] for v in visits})
        goals = sorted((r for r in rows if r[0] not in have and r[5] < r[6] and r[0] != "bonjour-cafe"), key=lambda r: (-r[5] / r[6], r[0]))
        near = sorted((r for r in goals if r[3] in FAMILIES and 0 < r[5]), key=lambda r: (FAMILIES.index(r[3]), r[6] - r[5], r[0]))
        left, all = near and near[0][6] - near[0][5], len(self.cafes)
        says = near and (f"Plus qu{'’un café' if left == 1 else f'e {left} cafés'} à Liège pour décrocher le sticker {near[0][1][8:]}\u00a0!" if near[0][0].split(":")[0] in ("bronze", "argent", "or")
                         else f"{'Plus qu’un pas' if left == 1 else f'Encore {left}'} pour {near[0][1]}.")
        hint = "Tous les cafés de la sélection sont dans ton passeport." if cafes == all else "Plus qu’un café à découvrir." if all - cafes == 1 else f"Encore {all - cafes} cafés à découvrir."
        undated = any(not v["day"] for v in visits)
        more = AILLEURS if self.scene == "villes" else []
        return {"signedIn": True, "woffees": fp.state["woffees"], "counts": {"cafes": cafes + sum(m[2] for m in more), "cities": int(cafes > 0) + len(more), "stickers": len(held)}, "pending": self.pending(), "activeCity": "liege",
                "cities": [{"slug": "liege", "name": "Liège", "countrySlug": "belgique", "cafes": cafes, "discovered": cafes > 0, "complete": cafes == all, "progress": {"current": cafes, "target": all, "hint": hint},
                            "firstDay": min((v["day"] for v in visits if v["day"]), default=None) if not undated else None, "stamp": "/brand/city-stamps/png/liege.png"},
                           *({"slug": m[0], "name": m[1], "countrySlug": "belgique", "cafes": m[2], "discovered": True, "complete": False, "progress": None, "firstDay": m[3], "stamp": f"/brand/city-stamps/png/{m[4]}.png"} for m in more)],
                "recent": [{k: v[k] for k in ("id", "day", "status", "drink", "cafe")} for v in visits if v["day"]][:5], "stickers": held,
                "goals": [{"id": r[0], "name": r[1], "description": r[2], "family": r[3], "art": r[4], "current": r[5], "target": r[6], "href": r[7]} for r in goals],
                "next": {"id": near[0][0], "text": says} if near else None, "streak": {"weeks": 3 if cafes else 0, "best": 5 if cafes else 0, "joker": False, "thisWeek": cafes > 0},
                "quest": {"label": "Retourne dans un café de ton passeport.", "href": "/fr/passport/journal/?vue=cafes", "cta": "Voir mes cafés", "done": False, "woffees": 20} if cafes else None}

    def tops(self, visits):
        drinks = [v["drink"] for v in visits if v["drink"]]
        return (max(sorted(set(drinks)), key=drinks.count), drinks) if drinks else (None, [])

    def month(self, asked):
        names = {"2026-10": "octobre 2026", "2026-11": "novembre 2026", "2026-12": "décembre 2026"}
        order = list(names)
        i = order.index(asked) if asked in order else 2
        rows = [v for v in fp.visits() if (v["day"] or "").startswith(order[i] + "-")]
        cafes, (drink, drinks) = len({v["cafe"]["id"] for v in rows}), self.tops(rows)
        new = len({v["cafe"]["id"] for v in rows} - {v["cafe"]["id"] for v in fp.visits() if v["day"] and v["day"] < order[i]})  # les mêmes chiffres que src/domain/manies.ts
        count = lambda n, one, many: {"value": n, "unit": many if n > 1 else one}
        return {"signedIn": True, "off": False, "month": order[i], "label": names[order[i]], "current": i == 2, "previous": order[i - 1] if i else None, "next": order[i + 1] if i < 2 else None, "passages": len(rows),
                "figures": [count(len(rows), "passage", "passages"), count(cafes, "café différent", "cafés différents")] + ([count(new, "nouveau café", "nouveaux cafés")] if new else []) if rows else [],
                "lines": [{"id": "boisson", "title": "Ta boisson du mois", "name": drink, "note": f"{drinks.count(drink)} de tes {len(drinks)} boissons notées"}] if len(drinks) > 1 else [],
                "shareText": f"Mon mois de {names[order[i]]} en cafés : {len(rows)} passages dans {cafes} cafés{f', dont {new} nouveaux' if new else ''}." if rows else None}

    def year(self):
        rows = [v for v in fp.visits() if (v["day"] or "").startswith("2026")]
        ids, (drink, drinks) = {v["cafe"]["id"] for v in rows}, self.tops(rows)
        here = sum(v["status"] == "confirmed" for v in rows)
        return {"signedIn": True, "year": 2026, "passages": len(rows), "shareText": f"Mon année 2026 en cafés : {len(ids)} cafés différents, {here} tampons sur place." if rows else None,
                "quartiers": sorted({self.by[i]["quartier"] for i in ids if i in self.by and self.by[i]["quartier"]}), "stickers": self.held() if rows else [],
                "screens": [{"id": "cafes", "title": "Tes cafés", "value": len(ids), "name": None, "unit": "cafés différents", "note": f"{len(rows)} passages en tout.", "recap": "cafés différents"},
                            {"id": "boisson", "title": "Ta boisson la plus prise", "value": None, "name": drink, "unit": f"notée {drinks.count(drink)} fois cette année", "note": None, "recap": "boisson la plus prise"}] if rows else []}

    def me(self, part, body):
        """Moi et ses écrans, tels que faux-site.py les rend, avec les vrais comptes de cette variante."""
        if part == "":
            visits = fp.visits()
            body["counts"]["toVisit"] = min(body["counts"]["toVisit"], len(TO_VISIT))  # sans le café disparu : ici, tous existent
            body["counts"].update(passages=len(visits), cafes=len({v["cafe"]["id"] for v in visits}), stickers=len(self.held()))
        elif part == "favorites":
            body["toVisit"] = [f | {"address": self.by[f["id"]]["address"]} for f in body["toVisit"] if f["id"] in self.by]
        elif part == "woffees" and self.kind == "unseul":  # rien gagné, rien dépensé : un relevé de soixante lignes finirait sous zéro
            body["entries"] = []
        elif part == "document":
            body["stickers"] = len(self.held())
        return body

    # Lire

    def get(self, path, query, s):
        """(statut, corps, en-têtes), ou None : les autres modules répondent."""
        q = dict(p.split("=", 1) for p in query.split("&") if "=" in p)
        if path == "/api/cafes.json":
            return 200, {"v": 1, "cafes": [c for c in self.cafes if q.get("city") in (None, "", c["citySlug"])]}, {}  # `tags`, `q` et `near` : l'app ne les envoie pas
        m = re.fullmatch(r"/api/cafes/([a-z0-9-]+)/([a-z0-9-]+)\.json", path)
        if m:
            return self.detail(*m.groups())
        if path == "/api/cities/liege.json" and self.data["city"]:
            return 200, self.data["city"], {}
        if path.startswith("/api/pages/") and s not in ("panne", "indispo"):  # le texte est public : le vrai, lu une fois ; sinon celui de faux_club.py
            if path not in self.texts and (raw := fetch(path)):
                self.texts[path] = json.loads(raw)
            return (200, self.texts[path], {}) if path in self.texts else None
        if path == "/recette/reperes.json":
            return 200, self.marks(), {}
        if path.startswith(("/media/", "/brand/")):
            return self.image(path, query)
        m = re.fullmatch(r"/api/visits/(01DEMO\w+)/photo/", path)
        if m and s != "sansphoto":  # la photo du membre : une vraie du café, faute d'en inventer une
            row = next((v for v in fp.visits() if v["id"] == m[1] and v["photo"]), None)
            photo = row and self.by.get(row["cafe"]["id"], {}).get("photo")
            return self.image(*photo["url"].split("?")) if photo else (404, b"", {})
        if s in ("invite", "indispo"):
            return None
        if path == "/api/me/passport/":
            return 200, self.passport(), {}
        if path == "/api/me/month/":
            return 200, self.month(q.get("m")), {}
        if path == "/api/me/year/":
            return 200, self.year(), {}
        return None

    def marks(self):
        """Des cafés choisis pour ce qu'ils montrent (slugs) ; tests/recette-ame.sh les met à la place de {fiche}, {bon} et {gagne}."""
        seen = {v["cafe"]["id"] for v in fp.visits()}
        near = [r[0].split(":")[2] for r in self.progress(fp.visits()) if r[3] == "quartier" and r[6] - r[5] == 1]
        return {"fiche": self.by["01ESSAI00"]["slug"], "bon": self.by["01ESSAI02"]["slug"], "vu": next((c["slug"] for c in self.cafes if c["key"] in seen), None),
                "gagne": next((c["slug"] for c in self.cafes if c["key"] not in seen and quartier_slug(c["quartier"] or "") in near), None),
                "focaux": [{"photo": k, **v} for k, v in self.focals.items()]}

    def detail(self, city, slug):
        body, cafe = self.data["details"].get(slug), next((c for c in self.cafes if (c["citySlug"], c["slug"]) == (city, slug)), None)
        if not body or not cafe:
            return 404, {"error": "not_found"}, {}
        if cafe["key"] not in self.words:
            return 200, body, {}
        who = lambda name: {"handle": name, "url": f"{SITE}/fr/membres/{name}/"}  # habitués et avis inventés, sur les six cafés qui ont un rôle
        at = "2026-12-20T09:00:00.000Z"
        return 200, body | {"cafe": body["cafe"] | {
            "regulars": {"crown": {**who("noe-fictif"), "days": 6}, "rows": [{"rank": 1, **who("noe-fictif"), "days": 6}, {"rank": 2, **who("lou-fictive"), "days": 4}, {"rank": 3, "handle": "zoe-fictive", "url": None, "days": 1}]},
            "reviews": {"liked": [{"tag": "calme", "label": "Calme", "count": 2}], "items": [
                {"id": "01AVISA", "author": "noe-fictif", "url": who("noe-fictif")["url"], "body": "Un filtre très doux, et de la place pour lire.", "createdAt": at, "tags": [{"tag": "calme", "label": "Calme"}], "reply": None},
                {"id": "01AVISB", "author": "Membre", "url": None, "body": "Service souriant.", "createdAt": at, "tags": [], "reply": "Merci, à bientôt !"}]}}}, {}

    def image(self, path, query=""):
        """Une image publique du site, gardée ici. Seulement les photos des cafés et les dessins de la marque : ce serveur n'ouvre rien d'autre."""
        m = IMAGE.fullmatch(path)
        if not m or not re.fullmatch(r"(v=[\w.]+)?", query):
            return 404, b"", {}
        asked = path + ("?" + query if query else "")
        file = self.folder / "images" / (hashlib.sha1(asked.encode()).hexdigest() + "." + m[1])
        if not file.exists():
            data = fetch(asked)
            if not data:
                return 404, b"", {}
            write(file, data)
        return 200, file.read_bytes(), {"content-type": TYPES[m[1]], "cache-control": "public, max-age=86400"}


if __name__ == "__main__":
    from faux_boutique import Boutique

    def shape(v):
        """Les clés et les types ; une liste vide ou un `null` vont avec tout."""
        return {k: shape(x) for k, x in v.items()} if isinstance(v, dict) else [shape(v[0])] if isinstance(v, list) and v else None if v is None or v == [] else "nombre" if type(v) in (int, float) else type(v).__name__

    def same(a, b, at=""):
        if a is None or b is None:
            return
        assert type(a) is type(b), (at, a, b)
        if isinstance(a, dict):
            assert a.keys() == b.keys(), (at, a.keys() ^ b.keys())
            for k in a:
                same(a[k], b[k], f"{at}.{k}")
        elif isinstance(a, list):
            same(a[0], b[0], at + "[]")
        else:
            assert a == b, (at, a, b)

    known = {p: shape(fp.get(p, "", "membre")[1]) for p in ("/api/me/passport/", "/api/me/month/", "/api/me/year/", "/api/me/journal/")}  # la forme d'avant, relue contre docs/api-mobile.md
    r = Reel()
    r.dress(Boutique(fp.state))
    for scene in ("neuf", "unseul", "actif", "villefinie", "pleine", "attente"):
        r.play(scene)
        for p, was in known.items():
            same(was, shape((r.get(p, "", scene) or fp.get(p, "", scene))[1]), scene + p)
        b, n = r.passport(), len(r.cafes)
        ids = [s["id"] for s in b["stickers"]]
        assert len(set(ids)) == len(ids) == b["counts"]["stickers"] and not set(ids) & {g["id"] for g in b["goals"]} and not any(s["family"] == "secret" for s in b["stickers"])
        assert b["counts"] == {"neuf": {"cafes": 0, "cities": 0, "stickers": 0}, "unseul": {"cafes": 0, "cities": 0, "stickers": 1}, "villefinie": {"cafes": n, "cities": 1, "stickers": len(ids)}}.get(scene, b["counts"])
        assert b["cities"][0]["complete"] == (scene in ("villefinie", "pleine")) and (b["goals"] == []) == (scene == "pleine") and b["pending"] == (scene == "attente")
        print(f"{scene:11}{b['counts']} à gagner {len(b['goals'])} ; {b['next'] and b['next']['text']}")
    r.play("villes")
    b = r.passport()
    same(known["/api/me/passport/"], shape(b), "villes")
    assert b["counts"]["cities"] == len(b["cities"]) == 3 and all((REPO / "public" / c["stamp"][1:]).is_file() for c in b["cities"])
    r.play("attente")
    out = json.dumps(r.leave([r.passport(), r.get("/api/cafes.json", "", "actif")[1]]), ensure_ascii=False)
    assert '"/brand/stickers/png/' in out and "/brand/stickers" not in out.replace('"/brand/stickers', ""), "un dessin garde son chemin public"
    assert "ESSAI" not in out and '"key"' not in out, "aucun café inventé ne sort"
    lost = [p["thumb"] for d in r.data["details"].values() for p in d["cafe"]["photos"] if not IMAGE.fullmatch(p["thumb"].split("?")[0])]
    assert not lost, lost[:3]
    print(f"vraies photos : ok ({n} cafés, {len(r.data['details'])} fiches, points focaux {r.focals})")

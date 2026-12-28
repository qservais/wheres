#!/usr/bin/env python3
"""Planches avant/après, à partir de deux dossiers de captures (recette-ame.sh, recette-surfaces.sh). Les images vont par nom.
   python3 mobile/ios/tests/planches.py <avant> <après> -o /tmp/planches                  une planche par capture
   python3 mobile/ios/tests/planches.py <avant> <après> -o /tmp/planches -n 3 passeport   trois paires par planche, seulement les noms qui commencent ainsi
   -r avant=apres     deux captures dont le nom a changé (sans .png, autant de fois que nécessaire)
   -H 1600            hauteur des captures sur la planche, en pixels (défaut 1400)
   --sips             n'utilise pas Pillow, même installé
Pillow s'il est là, sinon `sips` (macOS) pour réduire et ce fichier pour assembler. Une capture sans vis-à-vis est citée, jamais remplacée."""
import argparse, base64, pathlib, struct, subprocess, sys, tempfile, zlib

FOND, ENCRE, PALE = (0xF5, 0xED, 0xDA), (0x20, 0x44, 0xB8), (0xE4, 0xDC, 0xCA) # Crema, Cobalt, papier de service
MARGE, JOUR, BANDEAU = 48, 32, 84
# Les deux mots en Bowlby One (public/fonts), déjà tirés : largeur, puis opacités sur 56 lignes. Ni police à installer, ni bibliothèque.
MOTS = {
    "AVANT": (164, 'c-rllUA62W425f<7O;SYv490EV4)VUPz$wy1uVou&pPeQ8M2d7=)--ui@XhGlW#}}Khrd9*sx*4h7B7wY}o&5CUA5AP~B?F4rYE^UD>k!bxt|cVV{1w`ZV|wM6>9^EPqGJ_-*-Zoy!*b^tECLU9B?aPR4!G++I4L-<^HY7Hevaakozy7y0cNE0!&<cjvOv)zm6ue9D;Rw?!nR|D<CP|GB1C8R;RTy-L=Z<P1zjTdJy6#&hcX8Na~_8xL18XD1Lx3U#&0xCusTVa(syIUcS>M#*E^U8_~bvoN(XeyWKn{^QKUWo6ZiFhE7EGX`YzXXWQ<ZQu4DCY18bkw|1xg0fyytBe^L1qN%zg=))bI{xn}_6UNNUQ?@#M-fwCe1*}l*m=H29PWk|f?rkZjB7t*U`x(&gc*b6VWC&mIwP5G#>C@8{AYqC5}{Dn)q3#@y^IESyNy?}0Hr4J?l)?kG50bCs6`9k=`8Gq#Jk_98DlCcL?7b@Y5szBODwn+HjF!U$@r~ITOZ?$2LS^VEBozvDY{iN#=l9YR~Mtl8jaC(Y|%uXowsVnXsCAhx@O!&waDCWdG?u$?$o4ajAi!@#*)CDmZ561l}s#@4Ql4rJz{j#!y7E!Js6&j4QlR|o-nReFGtNQmU4XYbZk&_xA6%h)xE^aKGdk@ZtVlcda&MGv^rZ`qZ-_%e#Us?1q%#M#}+lX_5F-==ViILR2}dwYH&MKFQdJ4at539bZk<i+qIW*k=H&P#!PDIU0c=Y*7Y(b_1f+*?}B9Xt!m+x`WTJ&R02;?i63T)gIAkcxQ%^`e#d7K`LuGhlNRbWwQy_u7|W~jS`_w}&&S2%gHwV{wpqQ2D|b>a`2bJj-Fn!tXZ8b5!_hb'),
    "APRÈS": (163, 'c-rlmQI+f<42Ej~3s}Gc7O+qYSf~Xo)B+Z;fQ49KXSeN?BoNwtxTp8*<Z)=}M-uV}W|}_sv5!5_tTkGxM<Xufu=H5Q_+||M0i%5?qDlv1eykf+J{bLD84c`+pdZWV4mZZ<mmY8*rTD96{F*WV<P^MVjBAhWU#E&*pwyPVprE_eRiSWut#x^81hgMmXC=(A**+fl6q!m;rcW#~;?@tC0RSwQ5KV5rJmWmzi@1PTz{}&WRj4tdfzF^4<6MflfVeA}FkaRnqJpjmloV$aX@LOD0CDSTB*f5vcb4LeA}tZb5n>o1YLF*qarUthX+o}C!U;iEuFP6zql5_4G?QIy0S&V_gK~{XbLS?M5Ii`6d<JEZJI&OM?q2EE7NV{^s~VB!hz@y)BWeNB^vm5=jFmp@+%CS}pqW>1j;PQNjT9FGO-_MzDyHs<A=N7kg|)_wU4*>E5f!Nn4MAy3Qx2|mkku$CGe1m<UTh+slWhI9fXM4zC9OQp5f>ocMYM9Db?(L;>v*p$!fHEl_So~ji?|~BAc)2TQOHTC+_op3t`+A^2_mbU4AEl=?3Uhlw<1Y&l(iFo4@ez9G!i4~IT0O|n~V{n%0qF9WPezukt2QUwmJ3+;-tEM+|`5DhdS_ah?tc)zFa|kDM9MQVcW1X>(77+kU*#hOIR);zCstE+w0ZYs#&FSGUBR+iD1|hl|-YS)h-E|*;qG}`+NCXLweS(QL`qNZglBmedHaX6PrEgAmq4ILWTE_^O;HVMZ_OxX8QfL-0YcWJ}VtZt^Rxy5%t&5J79`E^94jyjf0G+<7r%q(lE|@GTcTCG#UGdiXEpcSzj0+7V{g#MO-8npgQ%UBDv_sao!5sZA4#$uA3CTfO{XHF*GB>pQmmkI=ZC=L<90>UFcD5V!K@b0?~-6LgXXJ(v+HKdsl>J>k6Wx*B;_+MwV_mG%JB@mwh`I?joW$mJy;#!kyOKxj@PI_k0^MUcIl_N};EYgm}nzeIj40Z-(#N((~dxww>KR#JOtiKX<NCh~<01bq|rk{M5fQjh(%B=Gp(Ye(dks7xGy9+5'),
}


class Toile:
    """Une image RVB en mémoire, ligne par ligne."""
    def __init__(self, w, h, fond=FOND):
        self.w, self.h, self.px = w, h, bytearray(bytes(fond) * (w * h))
    def pave(self, x, y, w, h, c):
        for j in range(y, y + h): self.px[(j * self.w + x) * 3:(j * self.w + x + w) * 3] = bytes(c) * w
    def poser(self, image, x, y):
        w, h, px = image
        for j in range(h): self.px[((y + j) * self.w + x) * 3:((y + j) * self.w + x + w) * 3] = px[j * w * 3:(j + 1) * w * 3]
    def ecrire(self, mot, x, y, c):
        w, serre = MOTS[mot]
        for i, a in enumerate(zlib.decompress(base64.b85decode(serre))):
            if a:
                p = ((y + i // w) * self.w + x + i % w) * 3
                self.px[p:p + 3] = bytes((n * a + v * (255 - a)) // 255 for n, v in zip(c, self.px[p:p + 3]))
    def enregistrer(self, f):
        rangs = b"".join(b"\0" + bytes(self.px[j * self.w * 3:(j + 1) * self.w * 3]) for j in range(self.h))
        bloc = lambda nom, d: struct.pack(">I", len(d)) + nom + d + struct.pack(">I", zlib.crc32(nom + d))
        f.write_bytes(b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 2, 0, 0, 0)) + bloc(b"IDAT", zlib.compress(rangs, 6)) + bloc(b"IEND", b""))


def lire_png(f):
    """PNG 8 bits non entrelacé, ce que rend sips : (largeur, hauteur, octets RVB). La transparence se pose sur le fond."""
    d, i, idat = f.read_bytes(), 8, b""
    while i < len(d):
        n, nom = struct.unpack(">I4s", d[i:i + 8]); corps = d[i + 8:i + 8 + n]; i += 12 + n
        if nom == b"IHDR": w, h, bits, genre, _, _, entrelace = struct.unpack(">IIBBBBB", corps)
        elif nom == b"IDAT": idat += corps
    if bits != 8 or genre not in (0, 2, 4, 6) or entrelace: raise ValueError(f"{f.name} : PNG {bits} bits de type {genre} non pris en charge, installer Pillow")
    k = {0: 1, 2: 3, 4: 2, 6: 4}[genre]; brut = zlib.decompress(idat); large = w * k; avant = bytearray(large); out = bytearray()
    for y in range(h):
        filtre = brut[y * (large + 1)]; r = bytearray(brut[y * (large + 1) + 1:(y + 1) * (large + 1)])
        if filtre == 1:
            for x in range(k, large): r[x] = (r[x] + r[x - k]) & 255
        elif filtre == 2:
            for x in range(large): r[x] = (r[x] + avant[x]) & 255
        elif filtre == 3:
            for x in range(large): r[x] = (r[x] + ((r[x - k] if x >= k else 0) + avant[x]) // 2) & 255
        elif filtre == 4:
            for x in range(large):
                a, b, c = r[x - k] if x >= k else 0, avant[x], avant[x - k] if x >= k else 0
                p = a + b - c; pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                r[x] = (r[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        avant = r
        if genre == 2: out += r
        else:
            ligne = bytearray(w * 3)
            for c in range(3):
                v = r[c if genre == 6 else 0::k]
                ligne[c::3] = v if genre == 0 else bytes((s * a + FOND[c] * (255 - a)) // 255 for s, a in zip(v, r[k - 1::k]))
            out += ligne
    return w, h, bytes(out)


def reduire(f, haut, sips):
    """La capture à la hauteur voulue, jamais agrandie : (largeur, hauteur, octets RVB)."""
    if not sips:
        from PIL import Image
        with Image.open(f) as im:
            im = im.convert("RGBA"); im.thumbnail((100_000, haut), Image.LANCZOS)
            sol = Image.new("RGBA", im.size, FOND + (255,)); sol.alpha_composite(im)
            return *sol.size, sol.convert("RGB").tobytes()
    taille = subprocess.run(["sips", "-g", "pixelHeight", str(f)], capture_output=True, text=True, check=True).stdout
    h = min(haut, int(taille.split("pixelHeight:")[1].split()[0]))
    with tempfile.TemporaryDirectory() as t:
        out = pathlib.Path(t) / "petit.png"
        subprocess.run(["sips", "-s", "format", "png", "--resampleHeight", str(h), str(f), "--out", str(out)], capture_output=True, check=True)
        return lire_png(out)


def planche(paires, haut, sips, sortie):
    images = [(reduire(a, haut, sips), reduire(b, haut, sips)) for a, b in paires]
    larges = [a[0] + JOUR + b[0] for a, b in images]
    toile = Toile(2 * MARGE + sum(larges) + 2 * MARGE * (len(images) - 1), 2 * MARGE + BANDEAU + max(i[1] for p in images for i in p))
    x = MARGE
    for k, ((a, b), large) in enumerate(zip(images, larges)):
        if k: toile.pave(x - MARGE - 1, MARGE, 3, toile.h - 2 * MARGE, PALE)
        for mot, image, gauche in (("AVANT", a, x), ("APRÈS", b, x + a[0] + JOUR)):
            toile.ecrire(mot, gauche, MARGE + 8, ENCRE)
            toile.pave(gauche - 2, MARGE + BANDEAU - 2, image[0] + 4, image[1] + 4, PALE) # un filet : une capture claire se fondrait dans le papier
            toile.poser(image, gauche, MARGE + BANDEAU)
        x += large + 2 * MARGE
    toile.enregistrer(sortie)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("avant", type=pathlib.Path); p.add_argument("apres", type=pathlib.Path); p.add_argument("noms", nargs="*")
    p.add_argument("-o", "--sortie", type=pathlib.Path, required=True); p.add_argument("-n", type=int, default=1); p.add_argument("-H", "--hauteur", type=int, default=1400)
    p.add_argument("-r", "--renomme", action="append", default=[]); p.add_argument("--sips", action="store_true")
    a = p.parse_intermixed_args()
    depot = pathlib.Path(__file__).resolve().parents[3]
    if depot in (a.sortie.resolve(), *a.sortie.resolve().parents): sys.exit("planches : pas dans le dépôt, il est public")
    if a.n < 1 or a.hauteur < 100: sys.exit("planches : -n au moins 1, -H au moins 100")
    for d in (a.avant, a.apres):
        if not d.is_dir(): sys.exit(f"planches : dossier introuvable, {d}")
    if not a.sips:
        try: import PIL.Image # noqa: F401
        except ImportError: a.sips = True
    choisi = lambda nom: not a.noms or any(nom.startswith(v) for v in a.noms)
    # Un échec de la recette laisse une capture d'aide, pas un écran à comparer.
    dossier = lambda d: {f.stem: f for f in sorted(d.glob("*.png")) if not f.stem.endswith("-echec")}
    avant, apres = dossier(a.avant), dossier(a.apres)
    for couple in a.renomme:
        vieux, _, neuf = couple.partition("=")
        if vieux not in avant or neuf not in apres: sys.exit(f"planches : -r {couple}, capture introuvable")
        avant[neuf] = avant.pop(vieux)
    noms = [n for n in apres if n in avant and choisi(n)]
    seuls = {"seulement avant": [n for n in avant if n not in apres and choisi(n)], "seulement après": [n for n in apres if n not in avant and choisi(n)]}
    if noms: a.sortie.mkdir(parents=True, exist_ok=True)
    for i in range(0, len(noms), a.n):
        lot = noms[i:i + a.n]; f = a.sortie / ("avant-apres-" + (lot[0] if a.n == 1 else f"{i // a.n + 1:02d}") + ".png")
        planche([(avant[n], apres[n]) for n in lot], a.hauteur, a.sips, f)
        print(f"{f} : {', '.join(lot)}")
    for quoi, liste in seuls.items():
        if liste: print(f"{quoi} : {', '.join(liste)}")
    if not noms: sys.exit("planches : aucune capture du même nom dans les deux dossiers")

if __name__ == "__main__": main()

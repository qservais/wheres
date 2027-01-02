#!/usr/bin/env python3
"""Ouvre des captures chiffrées reçues par le dépôt (docs/photos.md). Côté ChatGPT : Python 3 et le module `cryptography`, sans réseau.
À poser à côté de chiffrer.py.

python3 ouvrir.py cle <fichier de clé>                         crée la clé privée et affiche la clé publique, la seule à publier
python3 ouvrir.py ouvrir <fichier de clé> <sortie.zip> <morceau> [<morceau> …]   dans l'ordre : captures.zip.age.001, .002, …

La clé privée ne quitte jamais l'environnement de ChatGPT : ni dépôt, ni issue, ni commentaire.
"""
import base64, hashlib, hmac, os, sys
from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
from chiffrer import ALPHABET, _b64, _hkdf, _polymod

SECRET = "age-secret-key-"


def _bits(octets):
    b = "".join(f"{o:08b}" for o in octets)
    return [int(b[i:i + 5].ljust(5, "0"), 2) for i in range(0, len(b), 5)]


def _prefixe(hrp):
    return [ord(c) >> 5 for c in hrp] + [0] + [ord(c) & 31 for c in hrp]


def bech32(hrp, octets):
    data = _bits(octets)
    somme = _polymod(_prefixe(hrp) + data + [0] * 6) ^ 1
    return hrp + "1" + "".join(ALPHABET[v] for v in data + [somme >> 5 * (5 - i) & 31 for i in range(6)])


def lire_cle(chemin):
    with open(chemin, encoding="utf-8") as f:
        ligne = next((x.strip().lower() for x in f if x.upper().startswith("AGE-SECRET-KEY-1")), "")
    data = [ALPHABET.find(c) for c in ligne[len(SECRET) + 1:]]
    if not data or -1 in data or _polymod(_prefixe(SECRET) + data) != 1:
        raise SystemExit("Clé privée illisible.")
    bits = "".join(f"{v:05b}" for v in data[:-6])
    return X25519PrivateKey.from_private_bytes(bytes(int(bits[i:i + 8], 2) for i in range(0, 256, 8)))


def _un64(t):
    return base64.b64decode(t + b"=" * (-len(t) % 4))


def dechiffrer(chiffre, cle):
    fin = chiffre.find(b"\n--- ")
    bout = chiffre.find(b"\n", fin + 1)
    if fin < 0 or bout < 0 or not chiffre.startswith(b"age-encryption.org/v1\n"):
        raise SystemExit("Fichier age illisible : morceau manquant ou mauvais ordre ?")
    entete, sceau, reste = chiffre[:fin + 4], chiffre[fin + 5:bout], chiffre[bout + 1:]
    lignes, public, secret = entete.split(b"\n"), cle.public_key().public_bytes_raw(), None
    for i, ligne in enumerate(lignes):
        if not ligne.startswith(b"-> X25519 "):
            continue
        part = _un64(ligne.split(b" ")[2])
        enveloppe = _hkdf(cle.exchange(X25519PublicKey.from_public_bytes(part)), part + public, b"age-encryption.org/v1/X25519")
        try:
            secret = ChaCha20Poly1305(enveloppe).decrypt(bytes(12), _un64(lignes[i + 1]), None)
            break
        except InvalidTag:
            continue  # chiffré pour quelqu'un d'autre
    if secret is None:
        raise SystemExit("Ce fichier n'est pas chiffré pour cette clé.")
    if not hmac.compare_digest(_b64(hmac.new(_hkdf(secret, b"", b"header"), entete, hashlib.sha256).digest()), sceau):
        raise SystemExit("En-tête modifié.")
    flux, corps, pas = ChaCha20Poly1305(_hkdf(secret, reste[:16], b"payload")), reste[16:], 64 * 1024 + 16
    blocs = [corps[i:i + pas] for i in range(0, len(corps), pas)]
    try:
        return b"".join(flux.decrypt(i.to_bytes(11, "big") + bytes([i == len(blocs) - 1]), b, None) for i, b in enumerate(blocs))
    except InvalidTag:
        raise SystemExit("Contenu abîmé : morceau manquant ou mauvais ordre ?")


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "cle":
        cle = X25519PrivateKey.generate()
        with os.fdopen(os.open(sys.argv[2], os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as f:  # jamais par-dessus une clé existante
            f.write(bech32(SECRET, cle.private_bytes_raw()).upper() + "\n")
        print("Clé publique, à publier :", bech32("age", cle.public_key().public_bytes_raw()))
    elif len(sys.argv) > 4 and sys.argv[1] == "ouvrir":
        morceaux = []
        for nom in sys.argv[4:]:
            with open(nom, "rb") as f:
                morceaux.append(f.read())
        clair = dechiffrer(b"".join(morceaux), lire_cle(sys.argv[2]))
        with open(sys.argv[3], "wb") as f:
            f.write(clair)
        print(f"{sys.argv[3]} : {len(clair)} octets, SHA-256 {hashlib.sha256(clair).hexdigest()}")
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Chiffre un lot de photos pour le dépôt (docs/photos.md). Côté ChatGPT : Python 3 et le module `cryptography`, sans réseau.

python3 chiffrer.py <lot.zip> <identifiant du lot> <dossier de sortie> [taille d'un morceau en Mo, 4 par défaut]

Écrit lot.json et lot.zip.age.001, .002, … : ce sont les seuls fichiers à envoyer. Format age v1 (https://age-encryption.org/v1),
lisible seulement avec la clé privée du Mac. Ne jamais envoyer le ZIP ni une photo en clair.
"""
import base64, hashlib, hmac, json, os, re, sys
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
from cryptography.hazmat.primitives.hashes import SHA256
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

CLE = os.environ.get("CLE_AGE", "age1vldltyphcv6yjh82ty3n300ev49rlamuxg85eqv7efh52s50cd9snyswgn")  # clé publique du Mac d'import : rien de secret

ALPHABET = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"


def _polymod(values):
    chk = 1
    for v in values:
        top = chk >> 25
        chk = (chk & 0x1FFFFFF) << 5 ^ v
        for i, g in enumerate((0x3B6A57B2, 0x26508E6D, 0x1EA119FA, 0x3D4233DD, 0x2A1462B3)):
            chk ^= g if top >> i & 1 else 0
    return chk


def destinataire(cle):
    """age1… → 32 octets. La somme de contrôle refuse une clé mal recopiée."""
    hrp, data = cle[:3], [ALPHABET.index(c) for c in cle[4:]]
    if cle[:4] != "age1" or _polymod([ord(c) >> 5 for c in hrp] + [0] + [ord(c) & 31 for c in hrp] + data) != 1:
        raise SystemExit("Clé publique invalide.")
    bits = "".join(f"{v:05b}" for v in data[:-6])
    return bytes(int(bits[i:i + 8], 2) for i in range(0, 256, 8))


def _b64(b):
    return base64.b64encode(b).rstrip(b"=")


def _hkdf(ikm, salt, info):
    return HKDF(algorithm=SHA256(), length=32, salt=salt, info=info).derive(ikm)


def chiffrer(clair, cle):
    public, ephemere, secret = destinataire(cle), X25519PrivateKey.generate(), os.urandom(16)
    part = ephemere.public_key().public_bytes_raw()
    enveloppe = _hkdf(ephemere.exchange(X25519PublicKey.from_public_bytes(public)), part + public, b"age-encryption.org/v1/X25519")
    corps = ChaCha20Poly1305(enveloppe).encrypt(bytes(12), secret, None)
    entete = b"age-encryption.org/v1\n-> X25519 " + _b64(part) + b"\n" + _b64(corps) + b"\n---"
    sceau = hmac.new(_hkdf(secret, b"", b"header"), entete, hashlib.sha256).digest()
    nonce = os.urandom(16)
    flux, taille = ChaCha20Poly1305(_hkdf(secret, nonce, b"payload")), 64 * 1024
    blocs = [clair[i:i + taille] for i in range(0, len(clair), taille)] or [b""]
    return entete + b" " + _b64(sceau) + b"\n" + nonce + b"".join(
        flux.encrypt(i.to_bytes(11, "big") + bytes([i == len(blocs) - 1]), b, None) for i, b in enumerate(blocs))


def main():
    if len(sys.argv) not in (4, 5):
        raise SystemExit(__doc__)
    source, lot, sortie, mo = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]) if len(sys.argv) == 5 else 4
    if not re.fullmatch(r"WC-\d{8}-[A-Za-z0-9-]{1,60}", lot):
        raise SystemExit("Identifiant attendu : WC-AAAAMMJJ-Ville-xxxx")
    with open(source, "rb") as f:
        clair = f.read()
    chiffre, pas = chiffrer(clair, CLE), max(1, int(mo * 1024 * 1024))
    morceaux = [chiffre[i:i + pas] for i in range(0, len(chiffre), pas)]
    os.makedirs(sortie, exist_ok=True)
    fiche = {"lot": lot, "sha256": hashlib.sha256(clair).hexdigest(), "octets": len(clair), "morceaux": [
        {"nom": f"lot.zip.age.{i + 1:03d}", "sha256": hashlib.sha256(m).hexdigest()} for i, m in enumerate(morceaux)]}
    for m, d in zip(morceaux, fiche["morceaux"]):
        with open(os.path.join(sortie, d["nom"]), "wb") as f:
            f.write(m)
    with open(os.path.join(sortie, "lot.json"), "w", encoding="utf-8") as f:
        json.dump(fiche, f, indent=2)
    print(f"{len(morceaux)} morceau(x), SHA-256 du ZIP {fiche['sha256']}. À envoyer : tout {sortie}, dans depot-photos/{lot}/ sur la branche depot/photos/{lot}.")


if __name__ == "__main__":
    main()

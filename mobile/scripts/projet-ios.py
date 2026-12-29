#!/usr/bin/env python3
"""Inscrit au projet Xcode tout fichier .swift de App/App et de App/Shared qui n'y est pas encore, et retire ceux qui n'existent plus.
   python3 mobile/scripts/projet-ios.py            (sans effet si tout est à jour)
Cible d'un fichier neuf : App pour App/ et Shared/, Widget pour Widget/, Stickers pour Stickers/. Un fichier partagé par plusieurs cibles le dit
   dans ses cinq premières lignes : // Cibles : App, Widget, Stickers
Les identifiants viennent du chemin : deux branches qui ajoutent le même fichier écrivent la même ligne."""
import hashlib, pathlib, re
app = pathlib.Path(__file__).resolve().parent.parent / 'ios/App'
pbx = app / 'App.xcodeproj/project.pbxproj'
s = pbx.read_text()
uid = lambda kind, p: hashlib.md5(f'{kind}:{p}'.encode()).hexdigest()[:24].upper()
grp = lambda name: re.search(r'\t\t([0-9A-F]{24}) /\* ' + re.escape(name) + r' \*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n', s)

def into(gid, line):
    global s
    m = re.search(gid + r' /\*[^\n]*\*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n', s)
    s = s[:m.end()] + line + s[m.end():]

def compile_in(t, ref, n, folder):
    """Ajoute le fichier à la phase de compilation d'une cible, reconnue au fichier qu'elle contient déjà. Faux s'il y est."""
    global s
    known = {'App': 'NativeRoot.swift', 'Widget': 'NearbyWidget.swift', 'Stickers': 'StickersViewController.swift'}[t]
    i = s.index('/* Begin PBXSourcesBuildPhase section */'); j = s.index(f'/* {known} in Sources */,', i); k = s.rindex('files = (\n', i, j) + len('files = (\n')
    if f'/* {n} in Sources */' in s[k:s.index(');', k)]: return False
    b = uid('source' if t == 'App' else 'source ' + t, f'{folder}/{n}')
    s = s[:k] + f'\t\t\t\t{b} /* {n} in Sources */,\n' + s[k:]
    s = s.replace('/* Begin PBXBuildFile section */\n', f'/* Begin PBXBuildFile section */\n\t\t{b} /* {n} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {n} */; }};\n')
    return True

added, gone = [], []
names = {}
for f in [*(app / 'App').rglob('*.swift'), *(app / 'Shared').glob('*.swift')]: names.setdefault(f.name, []).append(str(f.relative_to(app)))
for n, where in names.items():
    if len(where) > 1: raise SystemExit(f'Deux fichiers portent le nom {n} : {", ".join(where)}. Xcode les refuse : en renommer un.')
for f in sorted((app / 'App').rglob('*.swift')) + [f for d in ('Shared', 'Widget', 'Stickers') for f in sorted((app / d).glob('*.swift'))]:
    n, folder = f.name, f.parent.name
    said = re.search(r'^// Cibles : (.+)$', '\n'.join(f.read_text().split('\n')[:5]), re.M)
    targets = [t.strip() for t in said[1].split(',')] if said else [folder if folder in ('Widget', 'Stickers') else 'App']
    known = re.search(r'([0-9A-F]{24}) /\* ' + re.escape(n) + r' \*/ = \{isa = PBXFileReference;', s)
    if known: # déjà là : seules les cibles annoncées qui manquent s'ajoutent
        if said and [t for t in targets if compile_in(t, known[1], n, folder)]: added.append(f'{folder}/{n} (cible)')
        continue
    g = grp(folder)
    if not g:
        gid, chemin = uid('groupe', folder), f.parent.relative_to(app / 'App') # hors de la f-string : avant Python 3.12, ses guillemets la fermeraient
        s = s.replace('/* Begin PBXGroup section */\n', '/* Begin PBXGroup section */\n'
            f'\t\t{gid} /* {folder} */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t);\n\t\t\tpath = "{chemin}";\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
        into(re.search(r'([0-9A-F]{24}) /\* Design \*/,', s) and next(m[1] for m in re.finditer(r'\t\t([0-9A-F]{24}) /\* [^\n]* \*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n(?:[^;]*?)/\* Design \*/,', s)), f'\t\t\t\t{gid} /* {folder} */,\n')
    else: gid = g[1]
    r = uid('fichier', f'{folder}/{n}')
    s = s.replace('/* Begin PBXFileReference section */\n', f'/* Begin PBXFileReference section */\n\t\t{r} /* {n} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{n}"; sourceTree = "<group>"; }};\n')
    into(gid, f'\t\t\t\t{r} /* {n} */,\n')
    for t in targets: compile_in(t, r, n, folder)
    added.append(f'{folder}/{n}')
here = {f.name for d in ('App', 'Shared', 'Widget', 'Stickers', 'CapApp-SPM') for f in (app / d).rglob('*.swift')}
for n in set(re.findall(r'lastKnownFileType = sourcecode\.swift; path = "?([^";]+?)"?;', s)):
    if pathlib.Path(n).name not in here:
        base = pathlib.Path(n).name
        s = ''.join(l for l in s.splitlines(True) if f'/* {base} */' not in l and f'/* {base} in Sources */' not in l); gone.append(base)
pbx.write_text(s)
print('ajoutés :', ', '.join(added) or 'aucun'); print('retirés :', ', '.join(gone) or 'aucun')

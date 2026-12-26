// Rapport de la semaine, lecture seule : contrôle du guide, liens, fichiers des photos, chiffres anonymes et ce qui a changé depuis le précédent.
// Garde aussi une copie des tables éditoriales sur ce Mac, sans membre : la restauration de Cloudflare ne remonte qu'à 30 jours.
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import path from 'node:path';
import { actions, comparer, controler, liens, type Anomalie } from '../../src/domain/ops/controle';
import { todayInBrussels } from '../../src/domain/secret-stickers';
import { photosEnLigne, VARIANTS } from '../photos/variantes';
import { run } from './_cli';
import { lire } from './_copie';
import { verifierLiens } from './_liens';
import { behaviours } from './behaviours';

async function fichiers(media: R2Bucket, rows: Awaited<ReturnType<typeof photosEnLigne>>): Promise<Anomalie[]> {
  const keys = new Set<string>();
  for (let cursor: string | undefined, more = true; more;) { const p = await media.list({ cursor }); p.objects.forEach((o) => keys.add(o.key)); more = p.truncated; cursor = p.truncated ? p.cursor : undefined; }
  return rows.flatMap((r) => { const gone = [r.key, ...VARIANTS.map((v) => v.key(r))].filter((k) => !keys.has(k)); return gone.length ? [{ cle: `fichier:${r.key}`, type: 'fichier', rang: gone.includes(r.key) ? 1 : 5, preuve: `${gone.length} absent(s)` } as Anomalie] : []; });
}

await run('npx tsx scripts/ops/rapport.ts --env dev|prod [--dossier <dossier privé>]', { dossier: { type: 'string' } }, 'lecture', async ({ db, env, args }) => {
  const now = new Date(), day = todayInBrussels(now), dir = typeof args.dossier === 'string' ? args.dossier : args.env === 'prod' ? path.join(homedir(), '.wheres-coffee/rapports') : null;
  const [web, rows] = [await liens(db).then((l) => verifierLiens(l)), await photosEnLigne(db)];
  const plus: Anomalie[] = [...web.casses.map((l) => ({ cle: l.cle, type: 'lien', rang: 4, preuve: l.url, cafe: l.cafe }) as Anomalie), ...await fichiers(env.MEDIA, rows)];
  const { anomalies, ignorees, acceptees } = await controler(db, now, plus), chiffres = await behaviours(db, day);
  // Le dernier rapport d'un autre jour : relancer le lundi ne compare pas le rapport à lui-même.
  if (dir) mkdirSync(dir, { recursive: true, mode: 0o700 });
  const last = dir ? readdirSync(dir).filter((f) => /^\d{4}-\d\d-\d\d\.json$/.test(f) && f < `${day}.json`).sort().at(-1) : undefined;
  const avant = last ? JSON.parse(readFileSync(path.join(dir!, last), 'utf8')) as { cles: string[]; chiffres: unknown } : null;
  const suite = comparer(avant?.cles ?? [], anomalies.map((a) => a.cle), acceptees, web.nonVerifiables.map((l) => l.cle), day);
  if (dir) {
    writeFileSync(path.join(dir, `copie-${day}.json`), JSON.stringify(await lire(env.DB)), { mode: 0o600 });
    writeFileSync(path.join(dir, `${day}.json`), JSON.stringify({ cles: suite.cles, chiffres }), { mode: 0o600 });
  }
  return {
    jour: day, aFaire: actions(anomalies).slice(0, 5), sujets: actions(anomalies).map((a) => `${a.nombre} × ${a.quoi}`), ignorees, liensNonVerifiables: web.nonVerifiables.length,
    // Seul ce rapport les lit : il les donne donc en entier.
    aReparer: anomalies.filter((a) => a.type === 'lien' || a.type === 'fichier').map(({ cle, cafe, preuve }) => ({ cle, cafe, preuve })),
    depuis: avant ? { le: last!.slice(0, 10), nouvelles: suite.nouvelles, reglees: suite.reglees } : 'premier rapport',
    chiffres, chiffresAvant: avant?.chiffres ?? null, copie: dir ? path.join(dir, `copie-${day}.json`) : null,
  };
});

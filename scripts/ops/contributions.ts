import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { todayInBrussels } from '../../src/domain/secret-stickers';
import { run } from './_cli';
import { OpsError } from './ops';
import { acceptContribution, closeContribution, listContributions, questionAnswers, reconcileStickers, reviewContribution, showContribution, toReopen, undoContribution } from '../../src/domain/contribution-review';

const USAGE = `contributions <commande> [id] --env dev|prod   (rien n'est écrit : une décision donne sa ligne « confirmer », à lancer après le oui)
  list [--status pending|review|accepted|refused|duplicate|withdrawn|cancelled|all] [--type hours|…] [--cafe <slug>]
  show <id>                     avant / proposé / maintenant, semblables, photo privée copiée en local
  export                        la file ouverte dans une page HTML locale
  review <id>                   passe « À vérifier » et repart de la valeur actuelle
  accept <id> --source "…" [--valeur '<json>'] [--cafe <slug>] [--lat … --lon …] [--gerant-prevenu] [--raison "…"]
  refuse <id> --raison "…" [--note "…"]        la raison est lue par le membre, la note reste interne
  duplicate <id> --de <id gardé>
  undo <id> [--gerant-prevenu] [--raison "…"]
  answers                       réponses aux questions des tickets, par café
  reconcile                     rejoue l'attribution des stickers`;

const dir = path.resolve(import.meta.dirname, '../../.wrangler/contributions');
const s = (v: unknown) => (typeof v === 'string' ? v : undefined);
/** Copie privée, sur ce Mac seulement (.wrangler n'est pas suivi par git). À effacer après la décision. */
async function savePhoto(bucket: R2Bucket, id: string, key: string | null) {
  const obj = key ? await bucket.get(key) : null;
  if (!obj) return null;
  mkdirSync(dir, { recursive: true });
  const file = path.join(dir, `${id}.webp`);
  writeFileSync(file, Buffer.from(await obj.arrayBuffer()));
  return file;
}
const esc = (v: unknown) => String(v ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

const LECTURES = ['list', 'show', 'export', 'answers'];
const options = {
  status: { type: 'string' }, type: { type: 'string' }, cafe: { type: 'string' }, source: { type: 'string' }, valeur: { type: 'string' }, raison: { type: 'string' },
  note: { type: 'string' }, de: { type: 'string' }, lat: { type: 'string' }, lon: { type: 'string' }, 'gerant-prevenu': { type: 'boolean' },
} as const;
type Ctx = Parameters<Parameters<typeof run>[3]>[0];
const decide = (apply: boolean) => async ({ db, env, args, positionals: [cmd = 'list', ref] }: Ctx) => {
  const id = () => ref ?? (() => { throw new OpsError(`Il manque l'identifiant.\n${USAGE}`); })();
  switch (cmd) {
    case 'list': {
      const [file, aRouvrir] = await Promise.all([listContributions(db, { status: s(args.status), kind: s(args.type), cafe: s(args.cafe) }), toReopen(db, todayInBrussels())]);
      return { total: file.length, ...(aRouvrir.length ? { aRouvrir } : {}), file };
    }
    case 'show': { const c = await showContribution(db, id()); return { ...c, photo: await savePhoto(env.MEDIA, c.id, c.photo) }; }
    case 'export': {
      const rows = await Promise.all((await listContributions(db)).map((r) => showContribution(db, r.id)));
      mkdirSync(dir, { recursive: true });
      const cards = await Promise.all(rows.map(async (c) => { const f = await savePhoto(env.MEDIA, c.id, c.photo); return `<article><h2>${esc(c.cafe?.name ?? 'Nouveau café')} · ${esc(c.type)}</h2><p>${esc(c.recu.slice(0, 10))} · ${esc(c.statut)} · <code>${esc(c.id)}</code>${c.revendique ? ' · <b>fiche tenue par son gérant</b>' : ''}${c.aChange ? ' · <b>la fiche a changé depuis</b>' : ''}</p><table><tr><th>Maintenant</th><td>${esc(c.maintenant)}</td></tr><tr><th>Proposé</th><td>${esc(c.propose)}</td></tr>${c.mot ? `<tr><th>Mot</th><td>${esc(c.mot)}</td></tr>` : ''}${c.semblables.length ? `<tr><th>Semblables</th><td>${esc(c.semblables.join(', '))}</td></tr>` : ''}${c.contradictoires.length ? `<tr><th>Contradictoires</th><td>${c.contradictoires.map((x) => esc(`${x.propose} (${x.id})`)).join('<br>')}</td></tr>` : ''}${c.ressemblants.length ? `<tr><th>Déjà au guide ?</th><td>${c.ressemblants.map((m) => esc(`${m.name}, ${m.address}`)).join('<br>')}</td></tr>` : ''}</table>${f ? `<img src="${esc(path.basename(f))}" alt="">` : ''}</article>`; }));
      const out = path.join(dir, 'file.html');
      writeFileSync(out, `<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>File des Éclaireurs</title><style>body{font:16px/1.5 system-ui;max-width:52rem;margin:2rem auto;padding:0 1rem}article{border-top:1px solid;padding:1rem 0}h2{margin:0}th{text-align:left;vertical-align:top;padding-right:1rem}img{max-width:100%;max-height:24rem}</style><h1>${rows.length} proposition${rows.length > 1 ? 's' : ''} à traiter</h1>${cards.join('')}</html>`);
      return { propositions: rows.length, page: out };
    }
    case 'review': return reviewContribution(db, id(), apply);
    case 'accept': return acceptContribution(db, env.MEDIA, id(), { value: s(args.valeur), source: s(args.source), cafe: s(args.cafe), lat: s(args.lat), lon: s(args.lon), managerOk: args['gerant-prevenu'] === true, reason: s(args.raison) }, apply);
    case 'refuse': return closeContribution(db, id(), 'refused', { reason: s(args.raison), note: s(args.note) }, apply);
    case 'duplicate': return closeContribution(db, id(), 'duplicate', { reason: s(args.raison), note: s(args.note), of: s(args.de) }, apply);
    case 'undo': return undoContribution(db, env.MEDIA, id(), { reason: s(args.raison), managerOk: args['gerant-prevenu'] === true }, apply);
    case 'answers': return questionAnswers(db);
    case 'reconcile': return reconcileStickers(db, apply);
    default: throw new OpsError(`Commande inconnue : ${cmd}\n${USAGE}`);
  }
};
run(USAGE, options, (_, [cmd = 'list']) => (LECTURES.includes(cmd) ? 'lecture' : 'confirmer'), decide(true), decide(false));

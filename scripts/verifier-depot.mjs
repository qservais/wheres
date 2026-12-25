// Le dépôt est public : refuse tout fichier suivi par Git qui ressemble à un accès ou à un export de la base. Lancé par la CI.
// shortcut: motifs connus seulement ; une règle de sticker secret ne se reconnaît pas par un motif, elle se voit en revue.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const NAME = /(^|\/)(\.env(\..*)?|\.dev\.vars.*|\.secrets|.*\.(p8|p12|pem|keystore|jks|mobileprovision|sqlite3?|db))$/i;
const TEXT = [[/-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----(?:\s|\\n)*[A-Za-z0-9+/=]{40}/, 'clé privée'], [/\b(?:ghp|gho|ghs|github_pat)_[A-Za-z0-9_]{30,}/, 'jeton GitHub'], [/INSERT INTO ["'`]?(?:user|session|account|verification|visits|contributions|woffee_ledger)["'`]?[\s(]/i, 'données de membres']];
export const suspect = (file, text) => (NAME.test(file) && !/\.example$/.test(file) ? 'nom de fichier' : TEXT.find(([re, why]) => re.test(text) && (why !== 'données de membres' || (file.endsWith('.sql') && !/^migrations\/\d{4}_/.test(file))))?.[1] ?? null);

if (process.argv[1] && import.meta.filename === process.argv[1]) {
  const assert = (ok, m) => { if (!ok) throw new Error(`contrôle du contrôle : ${m}`); };
  assert(suspect('a/AuthKey_X.p8', '') && suspect('.env.production', '') && suspect('x.sql', 'INSERT INTO "user" (id)') && suspect('x.ts', `-----BEGIN PRIVATE KEY-----\n${'A'.repeat(64)}`) && !suspect('migrations/seed/liege.sql', 'INSERT INTO cafes (id)'), 'motifs');
  const files = execFileSync('git', ['ls-files', '-z'], { encoding: 'utf8', maxBuffer: 1 << 26 }).split('\0').filter(Boolean);
  const bad = files.flatMap((f) => { let text = ''; try { text = readFileSync(f, 'utf8'); } catch { return []; } const why = suspect(f, text); return why ? [`${f} : ${why}`] : []; });
  if (bad.length) { console.error(`✗ À retirer du dépôt public :\n${bad.join('\n')}`); process.exit(1); }
  console.log(`✓ ${files.length} fichiers suivis, rien de privé reconnu`);
}

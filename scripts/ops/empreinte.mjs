// Compare deux copies d'une base, table par table, sans rien afficher de leur contenu (bascule, docs/gestion.md).
//   node scripts/ops/empreinte.mjs <base.sqlite> <reference.json>   : la première fois crée la référence, ensuite compare
import { DatabaseSync } from 'node:sqlite'; import { createHash } from 'node:crypto'; import { readFileSync, writeFileSync, existsSync } from 'node:fs';
const [,, file, ref] = process.argv, db = new DatabaseSync(file, { readOnly: true });
const was = existsSync(ref) ? JSON.parse(readFileSync(ref)) : null, out = {};
for (const { name } of db.prepare("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_cf_%' AND name NOT LIKE 'd1_%'").all()) {
  const cols = was?.[name]?.cols ?? db.prepare(`PRAGMA table_info("${name}")`).all().map((c) => c.name);
  const rows = db.prepare(`SELECT ${cols.map((c) => `"${c}"`).join(',')} FROM "${name}"`).all().map((r) => JSON.stringify(r)).sort();
  out[name] = { cols, n: rows.length, h: createHash('sha256').update(rows.join('\n')).digest('hex') };
}
if (!was) { writeFileSync(ref, JSON.stringify(out)); console.log(`référence : ${Object.keys(out).length} tables, ${Object.values(out).reduce((a, t) => a + t.n, 0)} lignes`); }
else { const bad = [...new Set([...Object.keys(was), ...Object.keys(out)])].filter((t) => was[t]?.h !== out[t]?.h); console.log(bad.length ? `DIFFÉRENTES : ${bad.map((t) => `${t} ${was[t]?.n}→${out[t]?.n}`).join(', ')}` : `identiques : ${Object.keys(out).length} tables`); }

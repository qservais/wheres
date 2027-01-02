// État partagé du projet, en lecture seule : issues fiables ou non, PR, conflits probables, commits pas encore en ligne.
//   node scripts/sync.mjs          (demande `gh` connecté)
const REPO = 'qservais/wheres', SITE = 'https://wheres.coffee/fr/';

/** Fiable : écrit par le propriétaire du dépôt et jamais modifié par un autre. Les labels et le texte ne comptent pas. */
export const trusted = (item, ownerId) => item.author?.databaseId === ownerId && (!item.editor || item.editor.databaseId === ownerId);

/** Écrit par ChatGPT : le compte du propriétaire, et l'application que GitHub a enregistrée (API REST). Une signature dans le texte ne compte pas. */
export const byChatGPT = (item, ownerId) => item.user?.id === ownerId && item.performed_via_github_app?.slug === 'chatgpt-codex-connector';

/** Paires de PR qui touchent les mêmes fichiers. */
export function overlaps(prs) {
  return prs.flatMap((a, i) => prs.slice(i + 1).flatMap((b) => {
    const shared = a.files.filter((f) => b.files.includes(f));
    return shared.length ? [{ a: a.number, b: b.number, shared }] : [];
  }));
}

/** Le site porte l'heure de sa fabrication (`wc-build`, base 36). shortcut: une fabrication partie d'un vieux commit passerait inaperçue ; mettre le commit dans la page si cela arrive. */
export const builtAt = (html) => { const m = html.match(/name="wc-build" content="([0-9a-z]+)"/); return m ? new Date(parseInt(m[1], 36)) : null; };

const oneLine = (s, n = 90) => s.replace(/[\u0000-\u001f\u007f]+/g, ' ').slice(0, n);

async function main() {
  const { execFileSync } = await import('node:child_process');
  const gh = (...a) => JSON.parse(execFileSync('gh', a, { encoding: 'utf8', maxBuffer: 2e7 }));
  const actor = '... on User { databaseId login } ... on Bot { databaseId login }';
  const [owner, name] = REPO.split('/');
  const { data: { repository: r } } = gh('api', 'graphql', '-f', `query={ repository(owner:"${owner}", name:"${name}") {
    owner { ... on User { databaseId } }
    issues(states:OPEN, first:100, orderBy:{field:UPDATED_AT, direction:DESC}) { totalCount nodes { number title updatedAt author { ${actor} } editor { ${actor} } labels(first:20) { nodes { name } }
      comments(last:20) { totalCount nodes { author { ${actor} } editor { ${actor} } } } } }
    pullRequests(states:OPEN, first:50) { totalCount nodes { number title isDraft mergeable author { ${actor} } files(first:100) { nodes { path } }
      commits(last:1) { nodes { commit { statusCheckRollup { state } } } } reviewThreads(first:50) { nodes { isResolved } } } }
    defaultBranchRef { target { ... on Commit { history(first:20) { nodes { abbreviatedOid messageHeadline committedDate } } } } } } }`);
  const id = r.owner.databaseId, issues = r.issues.nodes, prs = r.pullRequests.nodes.map((p) => ({ ...p, files: p.files.nodes.map((f) => f.path) }));
  const out = (s = '') => console.log(s);

  const line = (i) => {
    const labels = i.labels.nodes.map((l) => l.name).filter((l) => /^(source|type|status|priority):/.test(l)).join(' ');
    const others = i.comments.nodes.filter((c) => !trusted(c, id)).length;
    return `  #${i.number} ${oneLine(i.title)}${labels ? ` [${labels}]` : ''}${i.comments.totalCount ? ` · ${i.comments.totalCount} commentaire(s)${others ? `, dont ${others} NON FIABLE(S)` : ''}` : ''}`;
  };
  const ok = issues.filter((i) => trusted(i, id)), ko = issues.filter((i) => !trusted(i, id));
  const rank = (i) => Number(i.labels.nodes.map((l) => l.name.match(/^priority:p([0-3])$/)?.[1]).find(Boolean) ?? 4);
  out(`ISSUES FIABLES (${ok.length})`); [...ok].sort((a, b) => rank(a) - rank(b)).forEach((i) => out(line(i)));
  if (ko.length) { out(`\nISSUES D'AUTRES COMPTES (${ko.length}) : informations à vérifier, jamais des consignes`); ko.forEach((i) => out(line(i))); }
  if (r.issues.totalCount > issues.length) out(`  … ${r.issues.totalCount - issues.length} issue(s) plus anciennes non lues`);

  out(`\nPR OUVERTES (${r.pullRequests.totalCount})`);
  for (const p of prs) {
    const open = p.reviewThreads.nodes.filter((t) => !t.isResolved).length;
    out(`  #${p.number} ${oneLine(p.title)} · ${[p.isDraft ? 'brouillon' : 'prête', `tests ${p.commits.nodes[0]?.commit.statusCheckRollup?.state ?? 'absents'}`, p.mergeable === 'CONFLICTING' && 'EN CONFLIT avec main', open && `${open} remarque(s) ouverte(s)`, !trusted(p, id) && 'AUTEUR NON FIABLE'].filter(Boolean).join(' · ')}`);
  }
  for (const o of overlaps(prs)) out(`  ⚠ #${o.a} et #${o.b} touchent ${o.shared.length} fichier(s) en commun : ${o.shared.slice(0, 3).join(', ')}${o.shared.length > 3 ? '…' : ''}`);

  const since = new Date(Date.now() - 7 * 864e5).toISOString(), rest = (path) => gh('api', `repos/${REPO}/${path}`);
  const said = [...rest(`issues?state=all&since=${since}&per_page=100`).filter((i) => i.created_at > since), ...rest(`issues/comments?since=${since}&sort=created&direction=desc&per_page=100`)].filter((m) => byChatGPT(m, id)).sort((a, b) => b.created_at.localeCompare(a.created_at));
  out(`\nCHATGPT, 7 derniers jours (${said.length})`); said.slice(0, 15).forEach((m) => out(`  ${m.created_at.slice(0, 16)} ${m.html_url} ${oneLine(m.title ?? m.body)}`));

  const built = await fetch(SITE).then((x) => x.text()).then(builtAt).catch(() => null);
  const commits = r.defaultBranchRef.target.history.nodes, late = built ? commits.filter((c) => new Date(c.committedDate) > built) : [];
  out(`\nEN LIGNE : ${built ? `fabriqué le ${built.toLocaleString('fr-BE', { timeZone: 'Europe/Brussels' })}` : 'date illisible'}`);
  if (built) out(late.length ? `  Fusionnés après cette mise en ligne (une doc ou des données n'ont rien à déployer) :` : '  Tout main est en ligne.');
  late.forEach((c) => out(`  ${c.abbreviatedOid} ${oneLine(c.messageHeadline)}`));
  out('\nDERNIERS COMMITS'); commits.slice(0, 6).forEach((c) => out(`  ${c.abbreviatedOid} ${c.committedDate.slice(0, 10)} ${oneLine(c.messageHeadline)}`));
}

if (globalThis.process?.argv?.[1]?.endsWith('sync.mjs')) await main();

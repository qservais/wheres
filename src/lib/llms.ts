// /llms.txt et /llms-full.txt (format llmstxt.org), générés depuis le graphe de maillage. Jamais d'horaires ni de donnée Google.
import { served, tagLabel } from '../domain/cafes';
import { factLine, type Graph, type GraphCafe } from './linking';
import { OPEN_DAY } from './themes';

const plural = (n: number, one: string, many: string) => `${n} ${n > 1 ? many : one}`;

function head(g: Graph, u: (p: string) => string) {
  const n = g.cafes.length;
  return [
    "# Where's Coffee?",
    '',
    `> Guide indépendant des coffee shops, ville par ville, avec un passeport pour collectionner ses visites. ${plural(n, 'café', 'cafés')} dans ${plural(g.cities.length, 'ville', 'villes')}.`,
    '',
    'Chaque fiche est rédigée à partir de sources citées : sites officiels et réseaux sociaux des établissements, OpenStreetMap, presse et guides locaux. Aucun établissement ne paie pour figurer dans le guide. Les horaires ne sont pas repris ici : ils figurent sur chaque fiche.',
    '',
    '## Villes',
    '',
    ...g.cities.map((c) => `- [Les meilleurs cafés de ${c.name}](${u(c.path)}): ${plural(c.cafes.length, 'café', 'cafés')}, ${c.countryName}`),
    '',
    '## Thèmes',
    '',
    'Une page par intention, seulement quand elle liste au moins 3 cafés :',
    '',
    ...g.cities.flatMap((c) => c.pages.filter((p) => p.kind === 'cafes').map((p) => `- [${p.h1}](${u(p.path)}): ${plural(p.cafes.length, 'café', 'cafés')}`)),
    ...g.cities.map((c) => `- [Les cafés ouverts aujourd’hui à ${c.name}](${u(`${c.path}${OPEN_DAY.path}`)}): ouverts maintenant, plus tard, jours suivants et jours fériés, à l’heure de Bruxelles`),
    '',
    '## Quartiers',
    '',
    'Une page par quartier à partir de 3 cafés. Le quartier de chaque café figure dans la section Cafés et dans le graphe de liens internes :',
    '',
    ...g.cities.flatMap((c) => c.quartiers.map((q) => `- ${q.path ? `[${c.name} : ${q.name}](${u(q.path)})` : `${c.name} : ${q.name}`}: ${plural(q.cafes.length, 'café', 'cafés')}`)),
    '',
  ];
}

function about(u: (p: string) => string) {
  return [
    '## À propos',
    '',
    `- [Notre méthode](${u('/fr/methode/')}): ce que nous sélectionnons, nos sources, comment nous vérifions et corrigeons.`,
    `- [Comment vérifions-nous les horaires ?](${u('/fr/methode/horaires/')}): horaires habituels, jours particuliers annoncés par le café, jours fériés, mention « à confirmer », signaler une erreur.`,
    `- [Mentions légales](${u('/fr/mentions-legales/')})`,
    `- [Graphe des liens internes](${u('/maillage.json')}): pays, villes, pages thématiques, quartiers, cafés, voisins (JSON).`,
    `- [Version complète pour les modèles de langue](${u('/llms-full.txt')})`,
    '- Contact : contact@wheres.coffee',
    '',
  ];
}

export function llmsTxt(g: Graph, site: URL | string): string {
  const u = (p: string) => new URL(p, site).href;
  return [
    ...head(g, u),
    '## Cafés',
    '',
    ...g.cities.flatMap((c) => [
      `### ${c.name}`,
      '',
      ...c.cafes.map((x) => {
        const meta = [x.quartier, x.status === 'temp_closed' ? 'temporairement fermé' : null].filter(Boolean).join(', ');
        return `- [${x.name}](${u(x.path)}): ${meta ? `${meta}. ` : ''}${factLine(x)}`;
      }),
      '',
    ]),
    ...about(u),
  ].join('\n');
}

export function llmsFullTxt(g: Graph, site: URL | string, sources: Map<string, { url: string; type: string }[]>): string {
  const u = (p: string) => new URL(p, site).href;
  const cafe = (x: GraphCafe) => [
    `### ${x.name}`,
    '',
    `- Fiche : ${u(x.path)}`,
    `- Adresse : ${x.address}${x.postalCode ? `, ${x.postalCode}` : ''} ${x.cityName}`,
    x.quartier && `- Quartier : ${x.quartier}`,
    x.status === 'temp_closed' && '- Statut : temporairement fermé',
    served(x.specialties).length > 0 && `- Spécialités : ${served(x.specialties).join(', ')}`,
    x.tags.length > 0 && `- Repères : ${x.tags.map(tagLabel).join(', ')}`,
    x.nearby.length > 0 && `- Autour : ${x.nearby.map(u).join(', ')}`,
    '',
    x.editorialFr?.trim() || factLine(x),
    '',
    ...((sources.get(x.id) ?? []).length ? ['Sources :', ...(sources.get(x.id) ?? []).map((s) => `- ${s.url} (${s.type})`), ''] : []),
  ].filter((l) => l !== false && l !== null && l !== undefined);
  return [
    ...head(g, u),
    ...g.cities.flatMap((c) => [`## Cafés de ${c.name}`, '', ...c.cafes.flatMap(cafe)]),
    ...about(u),
  ].join('\n');
}

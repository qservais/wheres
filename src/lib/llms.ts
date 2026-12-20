// /llms.txt et /llms-full.txt (format llmstxt.org), générés depuis le graphe de maillage. Jamais d'horaires ni de donnée Google.
import { tagLabel } from '../domain/cafes';
import { factLine, type Graph, type GraphCafe } from './linking';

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
    '## Envies',
    '',
    ...g.cities.flatMap((c) => c.envies.map((e) => `- [${c.name} : ${e.title}](${u(e.path)}): ${plural(e.cafes.length, 'café', 'cafés')}. ${e.blurb}`)),
    '',
    '## Quartiers',
    '',
    'Pas de page dédiée par quartier. Le quartier de chaque café figure dans la section Cafés et dans le graphe de liens internes :',
    '',
    ...g.cities.map((c) => `- ${c.name} : ${c.quartiers.map((q) => `${q.name} (${q.cafes.length})`).join(', ')}`),
    '',
  ];
}

function about(u: (p: string) => string) {
  return [
    '## À propos',
    '',
    `- [Notre méthode](${u('/fr/methode/')}): ce que nous sélectionnons, nos sources, comment nous vérifions et corrigeons.`,
    `- [Mentions légales](${u('/fr/mentions-legales/')})`,
    `- [Graphe des liens internes](${u('/maillage.json')}): pays, villes, envies, quartiers, cafés, voisins (JSON).`,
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
    x.specialties.length > 0 && `- Spécialités : ${x.specialties.join(', ')}`,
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

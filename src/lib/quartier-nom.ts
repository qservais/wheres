// Comment un quartier s'appelle dans une phrase. Son nom de fiche (« Saint-Jacques / Avroy ») ne change nulle part ailleurs.
const COURT: Record<string, string> = { 'Saint-Jacques / Avroy': 'Avroy', 'Le Carré': 'Carré' };
const ARTICLE: Record<string, string> = { Centre: 'le Centre', Carré: 'le Carré', Longdoz: 'le Longdoz', Guillemins: 'les Guillemins' };
/** « Côté Avroy » : le nom d'usage, sans la seconde moitié d'un quartier double. */
export const quartierCourt = (name: string) => COURT[name] ?? name.split(' / ')[0];
/** « Pour finir le Centre. » */
export const leQuartier = (name: string) => ARTICLE[quartierCourt(name)] ?? quartierCourt(name);

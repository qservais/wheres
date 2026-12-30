// L'Accueil en JSON, pour l'app (docs/api-mobile.md). Les cafés y sont des identifiants : leur fiche vient de /api/cafes.json.
import { stickerPng } from '../lib/stickers';
import { lastCivilDay } from '../lib/offers';
import { stampPng } from '../lib/city-stamps';
import { planDe, type AccueilCafe, type accueilPublic, type AccueilMembre, type Couverture, type Edition, type Quartier, type Rappel, type Ville } from './accueil';
import { poseSelection, type Selection } from '../lib/selections';

export const cheminVille = (v: Pick<Ville, 'countrySlug' | 'slug'>, lang = 'fr') => `/${lang}/${v.countrySlug}/${v.slug}/`;
export const villeView = (v: Ville) => ({
  slug: v.slug, name: v.name, countrySlug: v.countrySlug, countryName: v.countryName, lat: v.lat, lon: v.lon, timezone: v.timezone, cafeCount: v.cafes,
  url: cheminVille(v), stamp: stampPng(v.slug), map: planDe(v.slug),
});
/** Où mène « Voir la sélection ». Deux adresses seulement : pas de page, les deux fiches suffisent.
 *  La page d'un thème garde son adresse et son ordre ; venue de l'Accueil, elle commence par les deux adresses montrées (`?dabord=`). */
export const lienSelection = (v: Ville, s: Selection<AccueilCafe>) =>
  (s.lien === 'paire' ? null : s.lien === 'theme' ? `${cheminVille(v)}cafes/${s.theme}/?dabord=${s.apercu.map((c) => c.slug).join(',')}` : `${cheminVille(v)}selections/${s.id}/`);
const selection = (v: Ville, s: Selection<AccueilCafe> | null) => s && {
  id: s.id, theme: s.theme, title: s.title, intro: s.intro, featured: s.featured, cafes: s.apercu.map((c) => c.id), count: s.n, url: lienSelection(v, s),
  /** La page du dossier, entière et dans son ordre : l'app la dessine elle-même. */ list: s.lien === 'page' ? s.cafes.map((c) => c.id) : null, pose: poseSelection(s.theme), until: s.until?.toISOString() ?? null,
};
const quartier = (v: Ville, q: Quartier | null) => q && { name: q.name, slug: q.slug, url: `${cheminVille(v)}${q.path}`, cafeCount: q.n, tourMeters: q.metres, sticker: q.sticker && stickerPng(q.sticker), cafe: q.cafe.id };
const couverture = (c: Couverture) => ({ cafe: c.cafe.id, angle: c.angle });

export const editionView = (e: Edition, a: ReturnType<typeof accueilPublic>) => ({
  v: 1, city: villeView(e.ville), day: e.day, issue: a.numero, covers: a.une.map(couverture), selection: selection(e.ville, a.selection), quartier: quartier(e.ville, a.quartier), until: e.next?.toISOString() ?? null,
});

const rappel = (r: Rappel | null) => r && (r.kind === 'bon' ? { kind: r.kind, id: r.id, title: r.title, cafeName: r.cafe, endsAt: r.endsAt.toISOString(), lastDay: lastCivilDay(r.endsAt) }
  : r.kind === 'objectif' ? { kind: r.kind, id: r.id, name: r.name, left: r.reste, current: r.p.current, target: r.p.target, sticker: r.sticker && stickerPng(r.sticker), cafe: r.cafe?.id ?? null }
    : r);
const envie = (x: { cafeId: string; raison: string } | null) => x && { cafe: x.cafeId, reason: x.raison };
export const membreView = (e: Edition, m: AccueilMembre) => ({
  v: 1, city: e.ville.slug, day: e.day, front: m.une, firstName: m.prenom, hidden: m.masquee, cover: m.couverture && couverture(m.couverture),
  suggestion: m.envies && { usual: { ...envie(m.envies.dhab)!, line: m.envies.phrase, drink: m.envies.dhab.boisson, closed: m.envies.dhab.ferme }, different: envie(m.envies.different), surprise: envie(m.envies.surprise) },
  stamp: m.tampon && {
    visit: m.tampon.visite, cafe: { slug: m.tampon.slug, name: m.tampon.name, quartier: m.tampon.quartier }, time: m.tampon.heure, first: m.tampon.premier, count: m.tampon.passages, until: m.tampon.jusqua.toISOString(), progress: m.tampon.progres,
    stickers: m.tampon.stickers.map((s) => ({ name: s.name, art: s.src && stickerPng(s.src) })),
  },
  reminder: rappel(m.rappel), progress: m.progres, selection: selection(e.ville, m.selection), quartier: quartier(e.ville, m.quartier), until: e.next?.toISOString() ?? null,
  nearby: m.deuxPas.map((p) => ({ cafe: p.id, bon: p.bon, ends: p.ends && new Date(p.ends).toISOString(), saved: !!p.garde })),
});

// Chercher et voir une fiche. Lecture seule : ni nom, ni e-mail, ni mot d'un membre, seulement des nombres.
import { and, asc, count, desc, eq, gte, inArray } from 'drizzle-orm';
import type { Db } from '../../db/client';
import { OFFER_STATUS, cafeGroupMembers, cafeGroups, cafeMedia, cafes, cities, contributions, fieldSources, openingExceptions, openingHours, placeLinks } from '../../db/schema';
import { normalizeName, resolveCafe } from '../cafe-ops';
import { jourDuCafe } from '../cafes';
import { isClaimed } from '../claims';
import { OPEN_STATUS } from '../contributions';
import { need } from './cafes';
import { auditPriorites, auditVoir } from './controle';
import type { Args } from './engine';
import { HOURS_OLD_DAYS } from './limits';
import { offres } from './offres';
import { notificationVoir, queteVoir, stickerVoir, villeVoir } from './progression';

const DAYS = ['lun', 'mar', 'mer', 'jeu', 'ven', 'sam', 'dim'];

async function chercher(db: Db, args: Args) {
  const words = normalizeName(need(args.q, 'q')).split(' ').filter(Boolean);
  const rows = await db.select({ slug: cafes.slug, nom: cafes.name, adresse: cafes.address, quartier: cafes.quartier, ville: cities.nameFr, statut: cafes.status }).from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).orderBy(asc(cafes.name), asc(cafes.slug));
  const trouves = words.length ? rows.filter((r) => { const text = normalizeName(`${r.nom} ${r.slug} ${r.adresse} ${r.quartier ?? ''} ${r.ville}`); return words.every((w) => text.includes(w)); }) : [];
  return { trouves: trouves.length, cafes: trouves.slice(0, 20) };
}

async function voir(db: Db, args: Args, now: Date) {
  const c = await resolveCafe(db, need(args.cafe, 'cafe')), today = await jourDuCafe(db, c.id, now);
  const [hours, dates, photos, sources, group, place, tenu, waiting] = await Promise.all([
    db.select().from(openingHours).where(eq(openingHours.cafeId, c.id)).orderBy(asc(openingHours.weekday), asc(openingHours.opens)),
    db.select().from(openingExceptions).where(and(eq(openingExceptions.cafeId, c.id), gte(openingExceptions.date, today))).orderBy(asc(openingExceptions.date)),
    db.select().from(cafeMedia).where(eq(cafeMedia.cafeId, c.id)).orderBy(asc(cafeMedia.position), asc(cafeMedia.id)),
    db.select().from(fieldSources).where(eq(fieldSources.cafeId, c.id)).orderBy(desc(fieldSources.verifiedAt)),
    db.select({ slug: cafeGroups.slug, nom: cafeGroups.name }).from(cafeGroupMembers).innerJoin(cafeGroups, eq(cafeGroups.id, cafeGroupMembers.groupId)).where(eq(cafeGroupMembers.cafeId, c.id)).get(),
    db.select({ id: placeLinks.placeId, statut: placeLinks.matchStatus }).from(placeLinks).where(eq(placeLinks.cafeId, c.id)).get(),
    isClaimed(db, c.id),
    db.select({ n: count() }).from(contributions).where(and(eq(contributions.cafeId, c.id), inArray(contributions.status, [...OPEN_STATUS]))).get(),
  ]);
  const age = (d: Date) => Math.floor((+now - +d) / 86_400_000), oldest = hours.length ? Math.max(...hours.map((h) => age(h.verifiedAt))) : null, live = photos.filter((p) => p.status === 'active');
  const aCompleter = [
    ...(!hours.length ? ['Aucun horaire.'] : oldest! > HOURS_OLD_DAYS ? [`Horaires relevés il y a ${oldest} jours : à revérifier.`] : []), ...(!live.length ? ['Aucune photo.'] : []),
    ...(live.some((p) => !p.rights && p.platform !== 'membre') ? ['Droits non notés sur au moins une photo.'] : []),
    ...(!c.editorialFr ? ['Aucun texte.'] : []), ...(!c.quartier ? ['Aucun quartier.'] : []), ...(!c.website && !c.instagram && !c.facebook ? ['Ni site ni réseau.'] : []), ...(!place ? ['Aucun lien Google.'] : []),
  ];
  return {
    cafe: c.name, slug: c.slug, statut: c.status, adresse: c.address, codePostal: c.postalCode, quartier: c.quartier, position: [c.lat, c.lon], site: c.website, instagram: c.instagram, facebook: c.facebook, telephone: c.phone, texte: c.editorialFr,
    pastilles: [...c.tags, ...c.specialties], enseigne: group ?? null, institution: !!c.institutionAt, chouchouRetire: !!c.popularSuppressedAt, lienGoogle: place ?? null,
    horaires: DAYS.map((d, i) => `${d} ${hours.filter((h) => h.weekday === i).map((h) => `${h.opens}-${h.closes}`).join(',') || (hours.length ? 'fermé' : '?')}`), horairesAgeJours: oldest,
    datesAVenir: dates.map((d) => ({ date: d.date, quoi: d.closed ? 'fermé' : `${d.opens}-${d.closes}`, statut: d.status, parLeGerant: d.source === 'owner' })),
    photos: photos.map((p, i) => ({ id: p.id, statut: p.erased ? 'effacée' : p.status === 'active' ? (p.id === live[0]?.id ? 'couverture' : 'en ligne') : 'masquée', rang: i + 1, credit: p.platform === 'membre' ? 'un membre' : p.platform === 'owner' ? 'le gérant' : p.author, origine: p.platform, droits: p.rights, cadrage: p.focalX === null ? null : [p.focalX, p.focalY] })),
    sources: sources.map((s) => ({ champ: s.field, source: s.sourceUrl, le: s.verifiedAt.toISOString().slice(0, 10) })), tenueParSonGerant: tenu, contributionsEnAttente: waiting?.n ?? 0, aCompleter,
  };
}

export const LECTURES = [
  { name: 'cafe chercher', usage: 'cafe chercher --q "<nom, rue ou quartier>"', options: ['q'], read: chercher },
  { name: 'offre voir', usage: `offre voir [--cafe <slug>] [--statut ${OFFER_STATUS.join('|')}]`, options: ['cafe', 'statut'], read: offres },
  { name: 'cafe voir', usage: 'cafe voir --cafe <slug>', options: ['cafe'], read: voir },
  { name: 'audit priorites', usage: 'audit priorites', options: [], read: auditPriorites },
  { name: 'audit voir', usage: 'audit voir [--type <type>]', options: ['type'], read: auditVoir },
  { name: 'sticker voir', usage: 'sticker voir [--sticker <id>] [--membre <identifiant ou e-mail>]', options: ['sticker', 'membre'], read: stickerVoir },
  { name: 'ville voir', usage: 'ville voir --ville <slug>', options: ['ville'], read: villeVoir },
  { name: 'quete voir', usage: 'quete voir [--membre <identifiant ou e-mail>]', options: ['membre'], read: queteVoir },
  { name: 'notification voir', usage: 'notification voir --cafe <slug>', options: ['cafe'], read: notificationVoir },
] as const;

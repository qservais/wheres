// Récap du mois par e-mail, sur inscription (user.email_recap). Uniquement des chiffres réels du mois écoulé.
// Désinscription sans connexion : jeton signé (HMAC) porté par chaque mail.
import { and, eq, gt, gte, inArray, isNull, lt, lte, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, collections, countries, secretStickers, user, userBadges, visits } from '../db/schema';
import { recapMail, sendMail, type Recap } from '../lib/email';
import { reachHref, stickerName, withinReach } from '../lib/sticker-collection';
import { evaluateBadges, loadGuide } from './badges';
import { NEW_DAYS } from './cafe-badges';
import { LISTED_STATUS } from './cafes';
import { addDays, localParts, todayInBrussels } from './secret-stickers';

const LANG = 'fr'; // le guide est publié en français
/**
 * Membres servis par passage du cron : 8 requêtes D1 et un envoi chacun, plus une quinzaine pour le passage, sous les 1 000 requêtes
 * qu'une invocation peut adresser à D1 (limite la plus stricte des deux pages de limites, formule payante).
 * shortcut: 4 passages le 1er (wrangler.jsonc) × 100 = 400 récaps par mois ; au-delà, élargir la plage horaire du cron.
 */
export const RECAP_BATCH = 100;
/** Refus du service d'envoi où rien n'est parti et qui vaudraient pour tout le lot (quota, débit, service ou domaine indisponible). */
const NOT_SENT = new Set(['E_RATE_LIMIT_EXCEEDED', 'E_DAILY_LIMIT_EXCEEDED', 'E_INTERNAL_SERVER_ERROR', 'E_EMAIL_SENDING_NOT_READY', 'E_ACCOUNT_SUSPENDED',
  'E_SENDER_NOT_VERIFIED', 'E_SENDER_DOMAIN_NOT_AVAILABLE', 'E_SENDER_DOMAIN_NOT_CONFIGURED']);

const enc = new TextEncoder();
const hmacKey = (secret: string) => crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify']);
const signed = (userId: string) => enc.encode(`recap-unsubscribe:${userId}`);

/** Jeton de désinscription : identifiant du membre + signature HMAC en hexadécimal. Sans échéance : le lien d'un vieux mail doit encore marcher. */
export async function unsubscribeToken(secret: string, userId: string): Promise<string> {
  const sig = new Uint8Array(await crypto.subtle.sign('HMAC', await hmacKey(secret), signed(userId)));
  return `${userId}.${[...sig].map((b) => b.toString(16).padStart(2, '0')).join('')}`;
}

/** Membre désigné par un jeton valide ; null : jeton absent, mal formé ou falsifié. */
export async function tokenUser(secret: string, token: string | null): Promise<string | null> {
  const [, userId, hex] = /^(.+)\.([0-9a-f]{64})$/.exec(token ?? '') ?? [];
  if (!userId) return null;
  const sig = Uint8Array.from(hex.match(/../g)!, (h) => parseInt(h, 16));
  return await crypto.subtle.verify('HMAC', await hmacKey(secret), sig, signed(userId)) ? userId : null; // comparaison à durée constante
}

/** Coupe le récap du membre désigné par un jeton valide. false : jeton invalide (rien ne change). */
export async function unsubscribe(db: Db, secret: string, token: string | null): Promise<boolean> {
  const userId = await tokenUser(secret, token);
  if (!userId) return false;
  await db.update(user).set({ emailRecap: false }).where(eq(user.id, userId));
  return true;
}

/**
 * Envoie les récaps du mois écoulé (cron du 1er). Renvoie le nombre de mails partis.
 * Sélection : inscrit, pas encore servi ce mois-ci, et soit jamais servi, soit une visite depuis le début du mois couvert par
 * son dernier mail. Un membre sans visite reçoit donc un seul « ton passeport t'attend », puis plus rien avant sa prochaine visite.
 * Chaque membre est marqué avant l'envoi (UPDATE conditionnel) : relancer le job n'envoie rien, et un envoi raté n'est pas retenté.
 * Deux exceptions : un refus du service (NOT_SENT) rend la main, ce membre et les suivants restent à servir au passage suivant ;
 * une erreur sur un membre (lecture D1…) le laisse non servi et n'arrête pas le lot.
 */
export async function sendMonthlyRecaps(db: Db, secret: string, site: string, now = new Date()): Promise<number> {
  const monthStart = `${todayInBrussels(now).slice(0, 7)}-01`; // 1er du mois courant, jour civil de Bruxelles
  const end = addDays(monthStart, -1);
  const start = `${end.slice(0, 7)}-01`;
  const monthStartMs = Date.parse(`${monthStart}T00:00:00Z`) - 2 * 3_600_000; // minuit à Bruxelles, au plus tôt (UTC+2 l'été)
  const notYet = sql`(${user.emailRecapSentAt} IS NULL OR ${user.emailRecapSentAt} < ${monthStartMs})`;
  const members = await db.select({ id: user.id, email: user.email, sentAt: user.emailRecapSentAt }).from(user).where(and(eq(user.emailRecap, true), notYet, sql`(
    ${user.emailRecapSentAt} IS NULL OR EXISTS (SELECT 1 FROM visits v WHERE v.user_id = ${user.id} AND v.retro IS NULL AND v.visited_on <= ${end}
      AND v.visited_on >= date(${user.emailRecapSentAt} / 1000, 'unixepoch', 'start of month', '-1 month')))`)).limit(RECAP_BATCH);
  if (!members.length) return 0;

  // Communs à tous les mails du passage : villes publiées (liens des objectifs) et cafés « Nouveau ! ».
  const [refCities, fresh] = await Promise.all([
    db.select({ slug: cities.slug, countrySlug: countries.slug }).from(collections).innerJoin(cities, eq(cities.id, collections.cityId))
      .innerJoin(countries, eq(countries.id, cities.countryId)).where(and(eq(collections.kind, 'city_reference'), eq(cities.status, 'published'))),
    db.select({ name: cafes.name, slug: cafes.slug, city: cities.nameFr, citySlug: cities.slug, countrySlug: countries.slug }).from(cafes)
      .innerJoin(cities, eq(cities.id, cafes.cityId)).innerJoin(countries, eq(countries.id, cities.countryId))
      .where(and(inArray(cafes.status, [...LISTED_STATUS]), eq(cities.status, 'published'), lte(cafes.guidePublishedAt, now), gt(cafes.guidePublishedAt, new Date(now.getTime() - NEW_DAYS * 86_400_000))))
      .orderBy(sql`${cafes.guidePublishedAt} DESC`).limit(3),
  ]);
  const countryOf = new Map(refCities.map((c) => [c.slug, c.countrySlug]));
  const published = new Set(countryOf.keys());
  const month = new Date(`${start}T12:00:00Z`).toLocaleDateString('fr-BE', { month: 'long', timeZone: 'UTC' });
  const [from, to] = [new Date(monthStartMs - 31 * 86_400_000), new Date(monthStartMs + 2 * 3_600_000)]; // stickers : fenêtre large, filtrée au jour civil
  const inMonth = (d: Date) => { const { day } = localParts(d); return day >= start && day <= end; };

  const guide = loadGuide(db); // sélections, pépites, compteurs du guide : une lecture pour tout le lot
  let sent = 0;
  for (const m of members) {
    try {
      const [seen, badges, secrets, { progress, info, awarded }] = await Promise.all([
        db.select({ cafeId: visits.cafeId, confirmation: visits.confirmation }).from(visits)
          .where(and(eq(visits.userId, m.id), isNull(visits.retro), gte(visits.visitedOn, start), lte(visits.visitedOn, end))),
        db.select({ id: userBadges.badgeId, at: userBadges.awardedAt }).from(userBadges).where(and(eq(userBadges.userId, m.id), gte(userBadges.awardedAt, from), lt(userBadges.awardedAt, to))),
        db.select({ at: secretStickers.awardedAt }).from(secretStickers).where(and(eq(secretStickers.userId, m.id), gte(secretStickers.awardedAt, from), lt(secretStickers.awardedAt, to))),
        evaluateBadges(db, m.id, now, { award: false, guide }), // lecture seule : le cron n'attribue rien
      ]);
      const reach = withinReach(progress, info, new Set(awarded), published);
      const recap: Recap = {
        month,
        cafes: new Set(seen.map((v) => v.cafeId)).size,
        confirmed: new Set(seen.filter((v) => v.confirmation === 'confirmed').map((v) => v.cafeId)).size,
        stickers: badges.filter((b) => inMonth(b.at) && info[b.id]).map((b) => stickerName(info[b.id])),
        secrets: secrets.filter((s) => inMonth(s.at)).length,
        reach: reach && { name: stickerName(info[reach.id]), left: reach.p.target - reach.p.current, href: site + reachHref(reach.id, info[reach.id], LANG, countryOf).href },
        fresh: fresh.map((c) => ({ name: c.name, city: c.city, href: `${site}/${LANG}/${c.countrySlug}/${c.citySlug}/${c.slug}/` })),
        passportUrl: `${site}/${LANG}/passport/`,
        unsubscribeUrl: `${site}/${LANG}/desabonnement/?t=${encodeURIComponent(await unsubscribeToken(secret, m.id))}`,
      };
      const [claimed] = await db.update(user).set({ emailRecapSentAt: now }).where(and(eq(user.id, m.id), eq(user.emailRecap, true), notYet)).returning({ id: user.id });
      if (!claimed) continue;
      try { await sendMail({ to: m.email, ...recapMail(recap) }); sent++; } catch (e) {
        const code = String((e as { code?: unknown }).code ?? '');
        console.error(JSON.stringify({ message: 'recap: envoi raté', userId: m.id, code, error: String(e) }));
        if (!NOT_SENT.has(code)) continue; // refus propre à ce membre ou issue inconnue : pas de second essai, pas de doublon
        await db.update(user).set({ emailRecapSentAt: m.sentAt }).where(eq(user.id, m.id));
        break; // ne pas marquer servis les suivants, ni entamer davantage le quota que partagent les mails de connexion
      }
    } catch (e) {
      console.error(JSON.stringify({ message: 'recap: membre ignoré', userId: m.id, error: String(e) }));
    }
  }
  console.info(JSON.stringify({ message: 'recap: passage terminé', month, sent, batch: members.length }));
  return sent;
}

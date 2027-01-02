// Schéma D1 (SQLite) — figé après la Task 2 : tout ajout passe par une nouvelle migration.
// Colonnes SQL en snake_case, propriétés TS en camelCase. Instants en ms epoch, dates « AAAA-MM-JJ », heures « HH:MM ».
import { sql } from 'drizzle-orm';
import { check, index, integer, primaryKey, real, sqliteTable, text, uniqueIndex } from 'drizzle-orm/sqlite-core';

const ts = (name: string) => integer(name, { mode: 'timestamp_ms' });
const bool = (name: string) => integer(name, { mode: 'boolean' });
/** CHECK (col IN (...)) pour garder les enums honnêtes côté base. */
const inList = (col: string, values: readonly string[]) => sql.raw(`${col} IN (${values.map((v) => `'${v}'`).join(', ')})`);

export const PUBLICATION_STATUS = ['draft', 'published'] as const;
export const CAFE_STATUS = ['draft', 'to_verify', 'published', 'temp_closed', 'closed'] as const;
export const SELECTION_STATUS = ['draft', 'published', 'withdrawn'] as const;
export const MEDIA_STATUS = ['active', 'removed'] as const;
export const MATCH_STATUS = ['proposed', 'confirmed', 'stale'] as const;
export const EXCEPTION_STATUS = ['pending', 'approved'] as const;
export const USER_ROLE = ['user', 'editor', 'admin'] as const;
export const VISIT_CONFIRMATION = ['declared', 'confirmed'] as const;
/** Visite passée (« souvenir ») : précision de la date saisie. NULL = visite du jour, consignée normalement. */
export const VISIT_RETRO = ['day', 'month', 'unknown'] as const;
/** « Qu'as-tu pris ? » : liste courte et fixe, une valeur par visite (libellés : DRINKS dans src/domain/collection.ts). */
export const VISIT_DRINK = ['espresso', 'filtre', 'cappuccino', 'flat-white', 'latte', 'matcha', 'chai', 'the', 'autre'] as const;
export const COLLECTION_KIND = ['city_reference', 'editorial'] as const;
export const PROOF_TYPE = ['domain_challenge', 'phone_callback', 'document'] as const;
export const CLAIM_STATUS = ['pending', 'verified', 'refused', 'disputed', 'revoked'] as const;
export const EDIT_STATUS = ['pending', 'approved', 'refused'] as const;
/** Les Éclaireurs du café : ce qu'un membre peut proposer, et où en est sa proposition (src/domain/contributions.ts). */
export const CONTRIBUTION_KIND = ['hours', 'exception', 'closure', 'address', 'attribute', 'photo', 'other', 'new_place'] as const;
export const CONTRIBUTION_STATUS = ['pending', 'review', 'accepted', 'refused', 'duplicate', 'withdrawn', 'cancelled'] as const;
export const OFFER_STATUS = ['draft', 'active', 'archived'] as const;
export const REVIEW_STATUS = ['published', 'hidden', 'removed'] as const;

// ── Géographie ────────────────────────────────────────────────────────────────

export const countries = sqliteTable('countries', {
  id: text('id').primaryKey(),
  slug: text('slug').notNull().unique(),
  nameFr: text('name_fr').notNull(),
  currency: text('currency').notNull(),
  status: text('status', { enum: PUBLICATION_STATUS }).notNull().default('draft'),
}, (t) => [check('countries_status', inList('status', PUBLICATION_STATUS))]);

export const cities = sqliteTable('cities', {
  id: text('id').primaryKey(),
  countryId: text('country_id').notNull().references(() => countries.id),
  slug: text('slug').notNull(),
  nameFr: text('name_fr').notNull(),
  lat: real('lat').notNull(),
  lon: real('lon').notNull(),
  status: text('status', { enum: PUBLICATION_STATUS }).notNull().default('draft'),
  introFr: text('intro_fr'),
  methodFr: text('method_fr'),
  /** Fuseau IANA de la ville : heures d'ouverture et programmation des sélections. */
  timezone: text('timezone').notNull().default('Europe/Brussels'),
  updatedAt: ts('updated_at').notNull(),
}, (t) => [
  uniqueIndex('cities_country_slug').on(t.countryId, t.slug),
  uniqueIndex('cities_slug').on(t.slug), // le slug d'une ville est dans l'id des stickers : unique dans le monde, une homonyme prend un autre slug
  check('cities_status', inList('status', PUBLICATION_STATUS)),
]);

// ── Cafés ─────────────────────────────────────────────────────────────────────

export interface CafeMenu {
  source_url: string; source_type: 'site' | 'instagram' | 'facebook' | 'livraison'; retrieved_at: string;
  sections: { name: string; items: { name: string; price: number | null; note: string | null }[] }[];
}

export const cafes = sqliteTable('cafes', {
  id: text('id').primaryKey(),
  cityId: text('city_id').notNull().references(() => cities.id),
  slug: text('slug').notNull(),
  name: text('name').notNull(),
  address: text('address').notNull(),
  postalCode: text('postal_code'),
  quartier: text('quartier'), // quartier affiché (timbres de quartier), posé par le seed
  lat: real('lat').notNull(),
  lon: real('lon').notNull(),
  coordsSource: text('coords_source'),
  website: text('website'),
  instagram: text('instagram'),
  facebook: text('facebook'),
  phone: text('phone'),
  specialties: text('specialties', { mode: 'json' }).$type<string[]>().notNull().default(sql`'[]'`),
  tags: text('tags', { mode: 'json' }).$type<string[]>().notNull().default(sql`'[]'`),
  priceNote: text('price_note'),
  menu: text('menu', { mode: 'json' }).$type<CafeMenu | null>(), // carte relevée sur une source officielle (data/liege/menus.json)
  editorialFr: text('editorial_fr'),
  editorialAuthor: text('editorial_author'),
  status: text('status', { enum: CAFE_STATUS }).notNull().default('draft'),
  verifiedAt: ts('verified_at'),
  /** Première publication réelle dans le guide (badge « Nouveau ! »). Posée une seule fois par l'ops ; null pour l'import initial. */
  guidePublishedAt: ts('guide_published_at'),
  /** Badge « Institution » : décision éditoriale manuelle (`cafe institution`). Null = pas une institution. Raison interne, jamais affichée. */
  institutionAt: ts('institution_at'),
  institutionReason: text('institution_reason'),
  /** Retrait éditorial du badge « Chouchou du coin » (calculé), sans toucher aux interactions. */
  popularSuppressedAt: ts('popular_suppressed_at'),
  createdAt: ts('created_at').notNull(),
  updatedAt: ts('updated_at').notNull(),
}, (t) => [
  uniqueIndex('cafes_city_slug').on(t.cityId, t.slug),
  index('cafes_city_status').on(t.cityId, t.status),
  check('cafes_status', inList('status', CAFE_STATUS)),
]);

/** Enseigne multi-adresses (affichage seulement) : chaque adresse reste un café distinct pour visites, scores, badges.
 * Groupement manuel (`cafe enseigne`), jamais heuristique, jamais entre deux villes. */
export const cafeGroups = sqliteTable('cafe_groups', {
  id: text('id').primaryKey(),
  cityId: text('city_id').notNull().references(() => cities.id),
  slug: text('slug').notNull(),
  name: text('name').notNull(),
  createdAt: ts('created_at').notNull(),
}, (t) => [uniqueIndex('cafe_groups_city_slug').on(t.cityId, t.slug)]);

export const cafeGroupMembers = sqliteTable('cafe_group_members', {
  cafeId: text('cafe_id').primaryKey().references(() => cafes.id, { onDelete: 'cascade' }),
  groupId: text('group_id').notNull().references(() => cafeGroups.id, { onDelete: 'cascade' }),
}, (t) => [index('cafe_group_members_group').on(t.groupId)]);

/** Provenance d'un champ de fiche (une ligne par source). */
export const fieldSources = sqliteTable('field_sources', {
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  field: text('field').notNull(),
  sourceUrl: text('source_url').notNull(),
  sourceType: text('source_type').notNull(),
  verifiedAt: ts('verified_at').notNull(),
}, (t) => [primaryKey({ columns: [t.cafeId, t.field, t.sourceUrl] })]);

export const cafeMedia = sqliteTable('cafe_media', {
  id: text('id').primaryKey(),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  r2Key: text('r2_key').notNull(),
  sourceUrl: text('source_url').notNull(),
  author: text('author').notNull(),
  platform: text('platform').notNull(),
  retrievedAt: ts('retrieved_at').notNull(),
  altFr: text('alt_fr'),
  status: text('status', { enum: MEDIA_STATUS }).notNull().default('active'),
  position: integer('position').notNull().default(0),
  /** Point à garder dans le cadre, de 0 à 1 depuis le coin en haut à gauche. Vide : le centre. */
  focalX: real('focal_x'),
  focalY: real('focal_y'),
  /** Origine des droits, donnée par Quentin. Vide sur les photos d'avant le lot 1. */
  rights: text('rights'),
  /** Fichiers effacés pour de bon : la photo ne peut plus revenir. */
  erased: bool('erased').notNull().default(false),
}, (t) => [
  index('cafe_media_cafe').on(t.cafeId, t.status, t.position),
  check('cafe_media_status', inList('status', MEDIA_STATUS)),
]);

/** Seul le Place ID Google est stocké (avec ses dates), jamais d'autre donnée Google. */
export const placeLinks = sqliteTable('place_links', {
  cafeId: text('cafe_id').primaryKey().references(() => cafes.id, { onDelete: 'cascade' }),
  provider: text('provider').notNull().default('google'),
  placeId: text('place_id').notNull(),
  matchStatus: text('match_status', { enum: MATCH_STATUS }).notNull().default('proposed'),
  matchedAt: ts('matched_at').notNull(),
  checkedAt: ts('checked_at'),
}, (t) => [
  check('place_links_provider', sql`provider = 'google'`),
  check('place_links_match_status', inList('match_status', MATCH_STATUS)),
]);

export const openingHours = sqliteTable('opening_hours', {
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  weekday: integer('weekday').notNull(), // 0 = lundi … 6 = dimanche
  opens: text('opens').notNull(),
  closes: text('closes').notNull(),
  source: text('source').notNull(),
  verifiedAt: ts('verified_at').notNull(),
}, (t) => [
  primaryKey({ columns: [t.cafeId, t.weekday, t.opens] }),
  check('opening_hours_weekday', sql`weekday BETWEEN 0 AND 6`),
]);

export const openingExceptions = sqliteTable('opening_exceptions', {
  id: text('id').primaryKey(),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  date: text('date').notNull(),
  closed: bool('closed').notNull(),
  opens: text('opens'),
  closes: text('closes'),
  note: text('note'),
  source: text('source').notNull(),
  createdBy: text('created_by'),
  status: text('status', { enum: EXCEPTION_STATUS }).notNull().default('pending'),
}, (t) => [
  index('opening_exceptions_cafe_date').on(t.cafeId, t.date),
  check('opening_exceptions_status', inList('status', EXCEPTION_STATUS)),
]);

// ── Better Auth (noms de tables imposés, IDs générés par Better Auth) ────────

export const user = sqliteTable('user', {
  id: text('id').primaryKey(),
  name: text('name').notNull(),
  email: text('email').notNull().unique(),
  emailVerified: bool('email_verified').notNull().default(false),
  image: text('image'),
  createdAt: ts('created_at').notNull(),
  updatedAt: ts('updated_at').notNull(),
  role: text('role', { enum: USER_ROLE }).notNull().default('user'),
  publicName: text('public_name'),
  lang: text('lang').notNull().default('fr'),
  handle: text('handle').unique(),
  profilePublic: bool('profile_public').notNull().default(false),
  /** Participation au classement avec le pseudo, indépendante du profil public (opt-in). */
  rankingOptIn: bool('ranking_opt_in').notNull().default(false),
  /** Récap du mois par e-mail : consentement explicite (coupé par défaut) et dernier envoi (garde anti double envoi). */
  emailRecap: bool('email_recap').notNull().default(false),
  emailRecapSentAt: ts('email_recap_sent_at'),
  /** Amis : cache ses tampons à ses amis (cafés, semaine, classement entre amis), sans rompre l'amitié. */
  friendsHideVisits: bool('friends_hide_visits').notNull().default(false),
  /** Éclaireurs : plus de question facultative sur le ticket. */
  hideQuestions: bool('hide_questions').notNull().default(false),
}, (t) => [check('user_role', inList('role', USER_ROLE))]);

export const session = sqliteTable('session', {
  id: text('id').primaryKey(),
  expiresAt: ts('expires_at').notNull(),
  token: text('token').notNull().unique(),
  createdAt: ts('created_at').notNull(),
  updatedAt: ts('updated_at').notNull(),
  ipAddress: text('ip_address'),
  userAgent: text('user_agent'),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
}, (t) => [index('session_user').on(t.userId)]);

export const account = sqliteTable('account', {
  id: text('id').primaryKey(),
  accountId: text('account_id').notNull(),
  providerId: text('provider_id').notNull(),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  accessToken: text('access_token'),
  refreshToken: text('refresh_token'),
  idToken: text('id_token'),
  accessTokenExpiresAt: ts('access_token_expires_at'),
  refreshTokenExpiresAt: ts('refresh_token_expires_at'),
  scope: text('scope'),
  password: text('password'),
  createdAt: ts('created_at').notNull(),
  updatedAt: ts('updated_at').notNull(),
}, (t) => [index('account_user').on(t.userId)]);

export const verification = sqliteTable('verification', {
  id: text('id').primaryKey(),
  identifier: text('identifier').notNull(),
  value: text('value').notNull(),
  expiresAt: ts('expires_at').notNull(),
  createdAt: ts('created_at'),
  updatedAt: ts('updated_at'),
}, (t) => [index('verification_identifier').on(t.identifier)]);

/** Limiteur de débit de Better Auth (`rateLimit.storage: 'database'`) : une ligne par IP et par chemin, purgée par Better Auth. */
export const rateLimit = sqliteTable('rate_limit', {
  id: text('id').primaryKey(),
  key: text('key').notNull().unique(),
  count: integer('count').notNull(),
  lastRequest: integer('last_request').notNull(),
});

/**
 * Liens et codes de connexion demandés pour une adresse sur l'heure en cours (plafond : src/auth/auth.ts).
 * `key` = SHA-256 de l'adresse : aucune adresse en clair, qu'elle ait un compte ou non. Lignes effacées passé l'heure.
 */
export const mailSends = sqliteTable('mail_sends', {
  key: text('key').primaryKey(),
  count: integer('count').notNull(),
  since: ts('since').notNull(),
});

// ── Collection personnelle ───────────────────────────────────────────────────

export const favorites = sqliteTable('favorites', {
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  createdAt: ts('created_at').notNull(),
}, (t) => [primaryKey({ columns: [t.userId, t.cafeId] })]);

/** Premier ajout d'un café à « À visiter », conservé même après retrait (sticker secret « Coché ! »). Privé, effacé avec le compte. */
export const favoriteAdds = sqliteTable('favorite_adds', {
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  firstAddedAt: ts('first_added_at').notNull(),
}, (t) => [primaryKey({ columns: [t.userId, t.cafeId] })]);

/** Un jour civil (Bruxelles) où le membre connecté a ouvert une page. Date seule : ni URL, ni IP, ni appareil. Purgé après 31 jours. */
export const activityDays = sqliteTable('activity_days', {
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  day: text('day').notNull(),
}, (t) => [primaryKey({ columns: [t.userId, t.day] })]);

/** Stickers secrets obtenus (catalogue privé côté serveur). seen_at : révélation déjà montrée. Aucun woffee, aucun effet de classement. */
export const secretStickers = sqliteTable('secret_stickers', {
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  stickerId: text('sticker_id').notNull(),
  awardedAt: ts('awarded_at').notNull(),
  seenAt: ts('seen_at'),
}, (t) => [primaryKey({ columns: [t.userId, t.stickerId] })]);

/** Jamais de position utilisateur ici : seul le statut de confirmation est stocké. */
export const visits = sqliteTable('visits', {
  id: text('id').primaryKey(),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  visitedOn: text('visited_on').notNull(),
  confirmation: text('confirmation', { enum: VISIT_CONFIRMATION }).notNull().default('declared'),
  notePrivate: text('note_private'),
  photoR2Key: text('photo_r2_key'),
  // Souvenir : day = visited_on exact ; month = 1er du mois ; unknown = jour de saisie (affiché « date inconnue »).
  // Sans CHECK : l'ajouter forcerait drizzle-kit à reconstruire la table ; les valeurs sont posées par addPastVisits seul.
  retro: text('retro', { enum: VISIT_RETRO }),
  /** Ce que le membre dit avoir bu : déclaration libre, jamais récompensée. Sans CHECK (même raison que retro) : posée par setVisitDrink seul. */
  drink: text('drink', { enum: VISIT_DRINK }),
  createdAt: ts('created_at').notNull(),
  /** Moment où la visite est passée « confirmée » (null avant 2026-12-21 : heure exacte inconnue, jamais reconstituée). */
  confirmedAt: ts('confirmed_at'),
}, (t) => [
  index('visits_user').on(t.userId, t.visitedOn),
  index('visits_cafe').on(t.cafeId, t.confirmation), // habitués d'un café, lus à chaque fiche
  uniqueIndex('visits_user_cafe_day').on(t.userId, t.cafeId, t.visitedOn),
  check('visits_confirmation', inList('confirmation', VISIT_CONFIRMATION)),
]);

export const collections = sqliteTable('collections', {
  id: text('id').primaryKey(),
  slug: text('slug').notNull().unique(),
  kind: text('kind', { enum: COLLECTION_KIND }).notNull(),
  cityId: text('city_id').references(() => cities.id),
  version: integer('version').notNull().default(1), // version courante
  titleFr: text('title_fr').notNull(),
}, (t) => [check('collections_kind', inList('kind', COLLECTION_KIND))]);

export const collectionItems = sqliteTable('collection_items', {
  collectionId: text('collection_id').notNull().references(() => collections.id, { onDelete: 'cascade' }),
  version: integer('version').notNull(),
  cafeId: text('cafe_id').notNull().references(() => cafes.id),
}, (t) => [primaryKey({ columns: [t.collectionId, t.version, t.cafeId] })]);

export const userBadges = sqliteTable('user_badges', {
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  badgeId: text('badge_id').notNull(),
  ruleVersion: integer('rule_version').notNull(),
  awardedAt: ts('awarded_at').notNull(),
}, (t) => [primaryKey({ columns: [t.userId, t.badgeId] })]);

// ── Propriétaires ────────────────────────────────────────────────────────────

export const businessClaims = sqliteTable('business_claims', {
  id: text('id').primaryKey(),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  role: text('role').notNull(),
  proEmail: text('pro_email').notNull(),
  proofType: text('proof_type', { enum: PROOF_TYPE }).notNull(),
  proofRef: text('proof_ref'),
  challengeToken: text('challenge_token'),
  status: text('status', { enum: CLAIM_STATUS }).notNull().default('pending'),
  reviewerId: text('reviewer_id'),
  reason: text('reason'),
  createdAt: ts('created_at').notNull(),
  decidedAt: ts('decided_at'),
}, (t) => [
  index('business_claims_cafe').on(t.cafeId, t.status),
  index('business_claims_user').on(t.userId, t.status),
  check('business_claims_proof_type', inList('proof_type', PROOF_TYPE)),
  check('business_claims_status', inList('status', CLAIM_STATUS)),
]);

/** Manager actif = revoked_at IS NULL. */
export const businessManagers = sqliteTable('business_managers', {
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  grantedAt: ts('granted_at').notNull(),
  revokedAt: ts('revoked_at'),
}, (t) => [primaryKey({ columns: [t.cafeId, t.userId] })]);

export const editRequests = sqliteTable('edit_requests', {
  id: text('id').primaryKey(),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  userId: text('user_id').references(() => user.id, { onDelete: 'set null' }),
  field: text('field').notNull(),
  oldValue: text('old_value'),
  newValue: text('new_value'),
  sensitive: bool('sensitive').notNull(),
  status: text('status', { enum: EDIT_STATUS }).notNull().default('pending'),
  createdAt: ts('created_at').notNull(),
  decidedBy: text('decided_by'),
}, (t) => [
  index('edit_requests_status').on(t.status, t.cafeId),
  check('edit_requests_status', inList('status', EDIT_STATUS)),
]);

// ── Woffees, likes, boutique ─────────────────────────────────────────────────

/**
 * Journal en ajout seul : le solde est la somme. (user_id, reason, ref) unique rend chaque gain idempotent
 * (ref = id de visite, id de badge ou id d'échange).
 */
export const woffeeLedger = sqliteTable('woffee_ledger', {
  id: text('id').primaryKey(),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  amount: integer('amount').notNull(),
  reason: text('reason').notNull(),
  ref: text('ref').notNull(),
  createdAt: ts('created_at').notNull(),
}, (t) => [uniqueIndex('woffee_ledger_user_reason_ref').on(t.userId, t.reason, t.ref)]);

/** voter = `u:<userId>` (membre) ou `a:<sha256>` (cookie anonyme salé). */
export const cafeLikes = sqliteTable('cafe_likes', {
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  voter: text('voter').notNull(),
  createdAt: ts('created_at').notNull(),
}, (t) => [primaryKey({ columns: [t.cafeId, t.voter] })]);

export const offers = sqliteTable('offers', {
  id: text('id').primaryKey(),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  title: text('title').notNull(),
  description: text('description'),
  cost: integer('cost').notNull(),
  stock: integer('stock').notNull(),
  startsAt: ts('starts_at'),
  endsAt: ts('ends_at'),
  status: text('status', { enum: OFFER_STATUS }).notNull().default('active'),
  /** Code fixe convenu avec le café, affiché à la place du code unique de l'échange (qui reste en base). */
  counterCode: text('counter_code'),
  // Règles des offres créées depuis le 25/12/2026. Vides sur les offres d'avant : le bon expire avec l'offre et se reprend sans limite.
  /** Jours de validité d'un bon après l'échange. `ends_at` n'arrête alors que la vente. */
  validityDays: integer('validity_days'),
  /** Jours avant de pouvoir reprendre un bon ; un seul bon à utiliser à la fois. */
  cooldownDays: integer('cooldown_days'),
  /** Une seule acquisition par membre, pour toujours. */
  once: integer('once', { mode: 'boolean' }).notNull().default(false),
}, (t) => [
  index('offers_status').on(t.status),
  check('offers_status', inList('status', OFFER_STATUS)),
  check('offers_cost', sql`cost > 0`),
  check('offers_stock', sql`stock >= 0`),
]);

export const redemptions = sqliteTable('redemptions', {
  id: text('id').primaryKey(),
  offerId: text('offer_id').notNull().references(() => offers.id, { onDelete: 'cascade' }),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  code: text('code').notNull().unique(),
  createdAt: ts('created_at').notNull(),
  usedAt: ts('used_at'),
  // Conditions figées à l'échange. `title` vide : bon d'une offre sans règles, il la suit.
  title: text('title'),
  description: text('description'),
  expiresAt: ts('expires_at'),
  /** Pas d'autre bon de cette offre avant cet instant. */
  againAt: ts('again_at'),
}, (t) => [index('redemptions_user').on(t.userId)]);

/** Stickers de la boutique échangés contre des woffees : un seul achat par (membre, sticker), débit `sticker:<id>` au journal. */
export const stickerPurchases = sqliteTable('sticker_purchases', {
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  stickerId: text('sticker_id').notNull(),
  createdAt: ts('created_at').notNull(),
}, (t) => [primaryKey({ columns: [t.userId, t.stickerId] })]);

// ── Avis des membres ─────────────────────────────────────────────────────────

/** Un avis par (membre, café). tags = tableau JSON de REVIEW_TAGS. hidden = signalé, en attente de décision ops. */
export const reviews = sqliteTable('reviews', {
  id: text('id').primaryKey(),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  body: text('body').notNull(),
  tags: text('tags', { mode: 'json' }).$type<string[]>().notNull().default([]),
  status: text('status', { enum: REVIEW_STATUS }).notNull().default('published'),
  createdAt: ts('created_at').notNull(),
  updatedAt: ts('updated_at').notNull(),
}, (t) => [
  uniqueIndex('reviews_user_cafe').on(t.userId, t.cafeId),
  index('reviews_cafe_status').on(t.cafeId, t.status, t.createdAt),
  check('reviews_status', inList('status', REVIEW_STATUS)),
  check('reviews_body', sql`length(body) <= 280`),
]);

/** reporter = `u:<userId>` ou `a:<sha256>` (même convention que cafe_likes). */
export const reviewReports = sqliteTable('review_reports', {
  reviewId: text('review_id').notNull().references(() => reviews.id, { onDelete: 'cascade' }),
  reporter: text('reporter').notNull(),
  reason: text('reason'),
  createdAt: ts('created_at').notNull(),
}, (t) => [primaryKey({ columns: [t.reviewId, t.reporter] })]);

/** Une seule réponse publique du gérant par avis. */
export const reviewReplies = sqliteTable('review_replies', {
  reviewId: text('review_id').primaryKey().references(() => reviews.id, { onDelete: 'cascade' }),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  managerUserId: text('manager_user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  body: text('body').notNull(),
  createdAt: ts('created_at').notNull(),
}, (t) => [check('review_replies_body', sql`length(body) <= 500`)]);

/** Blocage entre membres : le bloqueur ne voit plus les avis du bloqué. Jamais montré au bloqué. */
export const userBlocks = sqliteTable('user_blocks', {
  blockerId: text('blocker_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  blockedId: text('blocked_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  createdAt: ts('created_at').notNull(),
}, (t) => [primaryKey({ columns: [t.blockerId, t.blockedId] }), check('user_blocks_not_self', sql`blocker_id <> blocked_id`)]);

/**
 * Amitié réciproque sur demande : une ligne par demande, amitié quand accepted_at est posé.
 * to_handle : le pseudo saisi. to_id reste vide s'il n'existe pas : la demande est gardée quand même, pour que la réponse
 * et la liste « envoyées » soient les mêmes qu'un pseudo existe ou non. Une demande à quelqu'un qui a bloqué son auteur reste là aussi, jamais montrée.
 */
export const friendships = sqliteTable('friendships', {
  id: text('id').primaryKey(),
  fromId: text('from_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  toHandle: text('to_handle').notNull(),
  toId: text('to_id').references(() => user.id, { onDelete: 'cascade' }),
  createdAt: ts('created_at').notNull(),
  acceptedAt: ts('accepted_at'),
  /** Refusée ou bloquée par le destinataire : il ne la voit plus, son auteur la voit toujours « en attente » (rien ne dit que le pseudo existe). */
  declinedAt: ts('declined_at'),
}, (t) => [uniqueIndex('friendships_pair').on(t.fromId, t.toId), index('friendships_to').on(t.toId), check('friendships_not_self', sql`from_id <> to_id`)]);

// ── Journal et compteurs ─────────────────────────────────────────────────────

/** actor_id sans clé étrangère : anonymisé (NULL) à la suppression d'un compte, ou 'claude-ops'. */
// ── Les Éclaireurs du café ───────────────────────────────────────────────────

/**
 * Proposition d'un membre. File à part d'`edit_requests`, qui donne à un gérant le droit de publier : ici rien ne se publie sans décision
 * de la rédaction (scripts/ops/contributions.ts).
 */
export const contributions = sqliteTable('contributions', {
  id: text('id').primaryKey(),
  /** Posée par le formulaire : un double envoi retrouve la même proposition. */
  clientKey: text('client_key').notNull(),
  userId: text('user_id').references(() => user.id, { onDelete: 'set null' }),
  cafeId: text('cafe_id').references(() => cafes.id, { onDelete: 'set null' }),
  kind: text('kind', { enum: CONTRIBUTION_KIND }).notNull(),
  payload: text('payload', { mode: 'json' }).$type<Record<string, unknown>>().notNull(),
  /** Valeur de la fiche à l'envoi, puis juste après l'acceptation : la même lecture SQL, comparée avant toute écriture. */
  before: text('before'),
  after: text('after'),
  photoKey: text('photo_key'),
  status: text('status', { enum: CONTRIBUTION_STATUS }).notNull().default('pending'),
  /** Mot montré au membre avec la décision. */
  memberReason: text('member_reason'),
  duplicateOf: text('duplicate_of'),
  /** Source de la vérification et photo publiée, jamais montrées au membre. */
  source: text('source'),
  mediaId: text('media_id'),
  decidedBy: text('decided_by'),
  createdAt: ts('created_at').notNull(),
  decidedAt: ts('decided_at'),
}, (t) => [
  check('contributions_kind', inList('kind', CONTRIBUTION_KIND)),
  check('contributions_status', inList('status', CONTRIBUTION_STATUS)),
  uniqueIndex('contributions_client_key').on(t.userId, t.clientKey),
  index('contributions_user').on(t.userId, t.createdAt),
  index('contributions_cafe').on(t.cafeId, t.status),
  index('contributions_status').on(t.status, t.createdAt),
]);

/** Question facultative d'un ticket : une ligne par visite qui en a reçu une. `answer` : yes, no, unknown ou skip. */
export const contributionPrompts = sqliteTable('contribution_prompts', {
  visitId: text('visit_id').primaryKey().references(() => visits.id, { onDelete: 'cascade' }),
  userId: text('user_id').notNull().references(() => user.id, { onDelete: 'cascade' }),
  cafeId: text('cafe_id').notNull().references(() => cafes.id, { onDelete: 'cascade' }),
  field: text('field').notNull(),
  answer: text('answer'),
  askedAt: ts('asked_at').notNull(),
}, (t) => [index('contribution_prompts_user').on(t.userId, t.askedAt)]);

/** Sélections éditoriales de l'Accueil, par ville. Le thème automatique n'a pas de ligne : une ligne est une décision de la rédaction. */
export const selections = sqliteTable('selections', {
  id: text('id').primaryKey(),
  cityId: text('city_id').notNull().references(() => cities.id),
  /** Slug d'un thème de src/lib/selections.ts ; null : dossier libre, seulement les adresses épinglées. */
  theme: text('theme'),
  title: text('title').notNull(),
  intro: text('intro'),
  /** Identifiants de cafés : épinglés dans l'ordre voulu, et écartés. */
  pinned: text('pinned', { mode: 'json' }).$type<string[]>().notNull().default(sql`'[]'`),
  excluded: text('excluded', { mode: 'json' }).$type<string[]>().notNull().default(sql`'[]'`),
  featured: integer('featured', { mode: 'boolean' }).notNull().default(false),
  status: text('status', { enum: SELECTION_STATUS }).notNull().default('draft'),
  /** Début inclus, fin exclue. Fin vide : jusqu'au retrait. */
  startsAt: ts('starts_at'),
  endsAt: ts('ends_at'),
  createdBy: text('created_by'),
  createdAt: ts('created_at').notNull(),
  updatedAt: ts('updated_at').notNull(),
}, (t) => [
  index('selections_city').on(t.cityId, t.status, t.startsAt),
  check('selections_status', inList('status', SELECTION_STATUS)),
  check('selections_dates', sql`ends_at IS NULL OR (starts_at IS NOT NULL AND ends_at > starts_at)`),
]);

export const auditLog = sqliteTable('audit_log', {
  id: text('id').primaryKey(),
  actorId: text('actor_id'),
  action: text('action').notNull(),
  entity: text('entity').notNull(),
  entityId: text('entity_id'),
  payload: text('payload', { mode: 'json' }),
  createdAt: ts('created_at').notNull(),
  // Posés par le moteur d'opérations (src/domain/ops/engine.ts) ; absents des lignes plus anciennes.
  opKey: text('op_key'),
  channel: text('channel'),
  before: text('before', { mode: 'json' }),
  after: text('after', { mode: 'json' }),
  undoes: text('undoes'),
}, (t) => [index('audit_log_entity').on(t.entity, t.entityId), uniqueIndex('audit_log_op_key').on(t.opKey), uniqueIndex('audit_log_undoes').on(t.undoes)]);

export const apiUsage = sqliteTable('api_usage', {
  day: text('day').notNull(),
  api: text('api').notNull(),
  count: integer('count').notNull().default(0),
}, (t) => [primaryKey({ columns: [t.day, t.api] })]);

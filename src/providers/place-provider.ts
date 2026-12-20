// Rapprochement Google (ops uniquement) : on ne garde que le place_id, jamais displayName ni adresse Google.
import { and, isNull, lt, ne, or, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { apiUsage, placeLinks } from '../db/schema';

export interface PlaceCandidate { placeId: string; displayName: string; formattedAddress: string }
export interface PlaceQuery { name: string; address: string; city: string }
export interface PlaceProvider { searchCandidates(q: PlaceQuery): Promise<PlaceCandidate[]> }

export const DAILY_TEXT_SEARCH_CAP = 200;
const API = 'places.searchText';

export class QuotaExceeded extends Error {
  constructor() { super(`Plafond applicatif Google atteint (${DAILY_TEXT_SEARCH_CAP} Text Search/jour)`); this.name = 'QuotaExceeded'; }
}

/** Erreur HTTP Google typée. Le corps de réponse n'est jamais conservé ni loggé. */
export class PlaceProviderError extends Error {
  constructor(readonly status: number) {
    super(status === 403 ? 'Google Places : accès refusé (403)' : status === 429 ? 'Google Places : quota Google atteint (429)' : `Google Places : HTTP ${status}`);
    this.name = 'PlaceProviderError';
  }
}

/** Réserve un appel dans api_usage ; lève QuotaExceeded au-delà du plafond, avant tout appel réseau. */
async function reserveCall(db: Db, now: Date): Promise<void> {
  const day = now.toISOString().slice(0, 10);
  // Upsert atomique : n'incrémente que si on reste sous le plafond.
  const rows = await db.insert(apiUsage).values({ day, api: API, count: 1 })
    .onConflictDoUpdate({ target: [apiUsage.day, apiUsage.api], set: { count: sql`${apiUsage.count} + 1` }, setWhere: sql`${apiUsage.count} < ${DAILY_TEXT_SEARCH_CAP}` })
    .returning({ count: apiUsage.count });
  if (rows.length === 0) throw new QuotaExceeded();
}

export class GooglePlaceProvider implements PlaceProvider {
  constructor(
    private env: { GOOGLE_PLACES_SERVER_KEY: string },
    private db: Db,
    private fetchFn: typeof fetch = fetch,
    private now: () => Date = () => new Date(),
  ) {}

  async searchCandidates(q: PlaceQuery): Promise<PlaceCandidate[]> {
    await reserveCall(this.db, this.now());
    const res = await this.fetchFn('https://places.googleapis.com/v1/places:searchText', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': this.env.GOOGLE_PLACES_SERVER_KEY,
        'X-Goog-FieldMask': 'places.id,places.displayName,places.formattedAddress',
      },
      body: JSON.stringify({ textQuery: `${q.name} ${q.address} ${q.city}`, languageCode: 'fr', pageSize: 5 }),
    });
    if (!res.ok) { await res.body?.cancel(); throw new PlaceProviderError(res.status); }
    const data = (await res.json()) as { places?: { id: string; displayName?: { text?: string }; formattedAddress?: string }[] };
    return (data.places ?? []).map((p) => ({ placeId: p.id, displayName: p.displayName?.text ?? '', formattedAddress: p.formattedAddress ?? '' }));
  }
}

export class FakePlaceProvider implements PlaceProvider {
  calls: PlaceQuery[] = [];
  constructor(private candidates: PlaceCandidate[] = []) {}
  async searchCandidates(q: PlaceQuery) { this.calls.push(q); return this.candidates; }
}

const YEAR_MS = 365 * 24 * 3600 * 1000;

/** Cron hebdo : marque `stale` les rapprochements non revérifiés depuis plus de 12 mois. */
export async function markStalePlaceLinks(db: Db, now = new Date()): Promise<number> {
  const limit = new Date(now.getTime() - YEAR_MS);
  const rows = await db.update(placeLinks).set({ matchStatus: 'stale' })
    .where(and(
      ne(placeLinks.matchStatus, 'stale'),
      or(lt(placeLinks.checkedAt, limit), and(isNull(placeLinks.checkedAt), lt(placeLinks.matchedAt, limit))),
    ))
    .returning({ cafeId: placeLinks.cafeId });
  return rows.length;
}

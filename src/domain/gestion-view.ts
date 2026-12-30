// Espace de gestion : ce que lisent les pages et l'app. Chaque page et chaque route appelle requireAdmin avant. Aucun membre nommé.
import type { Db } from '../db/client';
import { CONTRIBUTION_KIND, CONTRIBUTION_STATUS } from '../db/schema';
import { CONTRIBUTIONS_PATH, frDates, SELECTIONS_PATH } from '../lib/gestion';
import { ACTION, actorName, cells, correctable, says, screenName, undoNote, warningOf } from '../lib/gestion-contributions';
import { actionSelection } from '../lib/gestion-selections';
import { t } from '../lib/i18n';
import { REMIND_AFTER_MS } from './contribution-mails';
import { contributionPlaces, contributionScreen, decisions, listContributions, nextContribution, REOPENABLE, toReopen } from './contribution-review';
import { formHours } from './contributions';
import { todayInBrussels } from './secret-stickers';
import { gestesSelections } from './selections-gestion';

export const QUEUE_MAX = 100, HISTORY_PAGE = 50;

/** La file, filtrée par l'adresse (statut, type, ville, cafe). Un groupe par signalement identique : le plus ancien le représente. */
export async function loadQueue(db: Db, q: URLSearchParams) {
  const pick = <T extends string>(k: string, from: readonly T[]) => from.find((v) => v === q.get(k));
  const places = await contributionPlaces(db);
  const cities = [...new Set(places.map((p) => p.city))].sort((a, b) => a.localeCompare(b, 'fr'));
  const f = { status: pick('statut', [...CONTRIBUTION_STATUS, 'all'] as const), kind: pick('type', CONTRIBUTION_KIND), city: pick('ville', cities), cafe: pick('cafe', places.map((p) => p.slug)) };
  const [rows, reopen] = await Promise.all([listContributions(db, { ...f, limit: f.status ? QUEUE_MAX : undefined }), toReopen(db, todayInBrussels())]);
  const inGroup = new Set<string>();
  const list = rows.filter((r) => { if (inGroup.has(r.id)) return false; r.semblables.forEach((id) => inGroup.add(id)); return true; }).map((r) => ({
    ...r, photoInGroup: r.photo || rows.some((o) => o.photo && r.semblables.includes(o.id)),
    late: ['pending', 'review'].includes(r.statut) && Date.now() - +new Date(r.recu) >= REMIND_AFTER_MS,
  }));
  return { places, cities, f, rows, reopen, list };
}

export async function queueView(db: Db, q: URLSearchParams) {
  const { places, cities, f, rows, reopen, list } = await loadQueue(db, q);
  return {
    total: rows.length, reopen: reopen.map((r) => ({ cafe: r.cafe, until: r.fin, id: r.contribution })),
    active: { statut: f.status ?? null, type: f.kind ?? null, ville: f.city ?? null, cafe: f.cafe ?? null },
    filters: {
      statut: [{ id: 'all', label: 'Tous' }, ...CONTRIBUTION_STATUS.map((s) => ({ id: s as string, label: t('fr', `contrib.status.${s}`) }))],
      type: CONTRIBUTION_KIND.map((k) => ({ id: k, label: t('fr', `contrib.kind.${k}`) })),
      ville: cities, cafe: places.map((p) => ({ id: p.slug, label: p.name })),
    },
    contributions: list.map((r) => ({
      id: r.id, name: r.nom ?? 'Nouveau café', city: r.ville, kind: r.type, kindLabel: t('fr', `contrib.kind.${r.type}`), status: r.statut, statusLabel: t('fr', `contrib.status.${r.statut}`),
      says: says(r.type, r.propose || r.mot || ''), reports: r.semblables.length + 1, conflict: r.contradictoires.length > 0, photo: r.photoInGroup, receivedAt: r.recu, late: r.late,
    })),
  };
}

/** Une proposition et ce qu'on peut en faire. `fresh` : connexion de moins de 24 h, sans quoi aucune décision ne passe. */
export async function detailView(db: Db, bucket: R2Bucket, id: string, me: string, fresh: boolean) {
  const s = await contributionScreen(db, bucket, id), { c, p, open } = s, cafe = s.cafe?.cafe, table = !['other', 'photo', 'new_place'].includes(p.kind);
  const photo = (x: string) => `/api/gestion/photo/${x}/`;
  const [hours, next] = await Promise.all([open && cafe ? formHours(db, cafe.id) : [], open ? undefined : nextContribution(db)]);
  return {
    id: c.id, name: screenName(p, cafe?.name), kind: c.kind, kindLabel: t('fr', `contrib.kind.${c.kind}`), status: c.status, statusLabel: t('fr', `contrib.status.${c.status}`), receivedAt: c.createdAt,
    cafe: cafe ? { id: cafe.id, name: cafe.name, address: cafe.address, postalCode: cafe.postalCode, status: cafe.status, city: s.cafe!.city, url: `/fr/${s.cafe!.path}`, hours } : null,
    author: c.userId ? { accepted: s.accepted } : null, photo: c.photoKey ? photo(c.id) : null,
    stale: s.stale, says: table ? null : says(c.kind, s.rows[0].after), rows: table ? s.rows.map((r) => cells(c.kind, p, r)) : [], text: p.text ?? null, value: p,
    near: s.near.map((m) => ({ name: m.name, address: m.address, url: m.href })),
    twins: s.twins.map((o) => ({ id: o.id, same: o.same, open: o.open, says: says(c.kind, o.says || o.text || 'Autre signalement'), at: o.at, photo: o.photo ? photo(o.id) : null })),
    history: s.history.map((h) => ({ action: ACTION[h.action] ?? h.action, by: actorName(h.actor, me), at: h.at })), source: c.source, memberReason: c.memberReason,
    decision: {
      confirm: !fresh, blocked: s.blocked, warning: warningOf(p) ?? null, managerMustKnow: s.claimed, undoNote: c.status === 'accepted' ? undoNote(p, !!c.mediaId) : null,
      actions: open ? [...(s.stale ? ['review'] : []), ...(s.blocked ? [] : ['accept']), ...(cafe && correctable(p) ? ['correct'] : []), 'refuse', ...(s.twins.length ? ['duplicate'] : [])]
        : [...(c.status === 'accepted' ? ['undo'] : []), ...(REOPENABLE.includes(c.status) ? ['reopen'] : [])],
    },
    next: next?.id ?? null,
  };
}

/** L'Historique du site : propositions et sélections ensemble. Chaque liste est lue jusqu'à une page entière, les plus récentes des deux font la page,
 *  et la suivante reprend juste avant la dernière montrée : aucune ligne ne se perd ni ne se répète. */
export async function historiquePage(db: Db, before?: number) {
  const f = { before: before ? new Date(before) : undefined, limit: HISTORY_PAGE }, [props, sels] = await Promise.all([decisions(db, f), gestesSelections(db, f)]);
  const rows = [
    ...props.map((r) => ({ at: r.at, actor: r.actor, href: `${CONTRIBUTIONS_PATH}${r.id}/`, action: ACTION[r.action] ?? r.action, name: r.cafe ?? String(r.payload.name ?? 'Nouveau café'), kind: t('fr', `contrib.kind.${r.kind}`) })),
    ...sels.map((r) => ({ at: r.at, actor: r.actor, href: `${SELECTIONS_PATH}${r.id}/`, action: actionSelection(r), name: r.title, kind: `Sélection, ${r.city}` })),
  ].sort((a, b) => +b.at - +a.at).slice(0, HISTORY_PAGE);
  return { rows, next: rows.length === HISTORY_PAGE ? +rows[HISTORY_PAGE - 1].at : null };
}

/** Pour l'app : les propositions seulement, les seules qu'elle sait ouvrir. */
export async function historyView(db: Db, me: string, before?: number) {
  const rows = await decisions(db, { before: before ? new Date(before) : undefined, limit: HISTORY_PAGE });
  return {
    decisions: rows.map((r) => ({ id: r.id, action: ACTION[r.action] ?? r.action, name: r.cafe ?? String(r.payload.name ?? 'Nouveau café'), kind: r.kind, kindLabel: t('fr', `contrib.kind.${r.kind}`), by: actorName(r.actor, me), at: r.at })),
    next: rows.length === HISTORY_PAGE ? +rows[HISTORY_PAGE - 1].at : null,
  };
}

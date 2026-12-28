// Réglages d'un membre gardés en base, pour Paramètres et pour l'app. Ceux d'un appareil (« Comme d'hab ? », manies, « À deux pas ») sont des cookies : lib/comme-dhab.ts.
import { eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { user } from '../db/schema';
import { LANGS, type Lang } from '../lib/i18n';
import { ProfileError, updateProfile } from './leaderboard';
import { listBlocked } from './reviews';

export async function loadSettings(db: Db, userId: string) {
  const [pub, blocked] = await Promise.all([
    db.select({ handle: user.handle, publicName: user.publicName, lang: user.lang, profilePublic: user.profilePublic, rankingOptIn: user.rankingOptIn, emailRecap: user.emailRecap, hideQuestions: user.hideQuestions, friendsHideVisits: user.friendsHideVisits }).from(user).where(eq(user.id, userId)).get(),
    listBlocked(db, userId),
  ]);
  return { pub, blocked };
}

export interface SettingsPatch { handle?: string | null; publicName?: string; lang?: string; emailRecap?: boolean; visitQuestions?: boolean; profilePublic?: boolean; rankingOptIn?: boolean; friendsHideVisits?: boolean }

/** Enregistre ce qui est donné, rien d'autre. Cacher ses passages passe en premier : un pseudo refusé ne doit pas laisser visible ce que le membre vient de cacher. */
export async function saveSettings(db: Db, userId: string, p: SettingsPatch): Promise<void> {
  const publicName = p.publicName?.trim().replace(/\s+/g, ' ');
  if (publicName && publicName.length > 40) throw new ProfileError(422, 'Le nom public fait 40 caractères au plus.');
  if (p.lang !== undefined && !LANGS.includes(p.lang as Lang)) throw new ProfileError(422, 'Langue inconnue.');
  if (p.friendsHideVisits !== undefined) await db.update(user).set({ friendsHideVisits: p.friendsHideVisits }).where(eq(user.id, userId));
  if (p.handle !== undefined || p.profilePublic !== undefined || p.rankingOptIn !== undefined) await updateProfile(db, userId, { handle: p.handle, profilePublic: p.profilePublic, rankingOptIn: p.rankingOptIn });
  const rest = {
    ...(publicName !== undefined && { publicName: publicName || null }), ...(p.lang !== undefined && { lang: p.lang }),
    ...(p.emailRecap !== undefined && { emailRecap: p.emailRecap }), ...(p.visitQuestions !== undefined && { hideQuestions: !p.visitQuestions }),
  };
  if (Object.keys(rest).length) await db.update(user).set({ ...rest, updatedAt: new Date() }).where(eq(user.id, userId));
}

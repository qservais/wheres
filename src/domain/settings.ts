// Réglages d'un membre gardés en base, pour Paramètres et pour l'app. Ceux d'un appareil (« Comme d'hab ? », manies, « À deux pas ») sont des cookies : lib/comme-dhab.ts.
import { eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { user } from '../db/schema';
import { listBlocked } from './reviews';

export async function loadSettings(db: Db, userId: string) {
  const [pub, blocked] = await Promise.all([
    db.select({ handle: user.handle, publicName: user.publicName, lang: user.lang, profilePublic: user.profilePublic, rankingOptIn: user.rankingOptIn, emailRecap: user.emailRecap, hideQuestions: user.hideQuestions, friendsHideVisits: user.friendsHideVisits }).from(user).where(eq(user.id, userId)).get(),
    listBlocked(db, userId),
  ]);
  return { pub, blocked };
}

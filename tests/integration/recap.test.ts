import { env } from 'cloudflare:workers';
import { beforeAll, describe, expect, it, vi } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { exportAccount } from '../../src/domain/account';
import { evaluateBadges } from '../../src/domain/badges';
import { sendMonthlyRecaps, unsubscribe, unsubscribeToken } from '../../src/domain/recap';
import { recapMail } from '../../src/lib/email';
import { SCC, SECRET_STICKERS } from '../../src/secret/scc/catalog';
import { SECRET_I18N } from '../../src/secret/scc/i18n';
import { seedUser, seedWorld } from '../helpers/fixtures';

const SECRET = env.BETTER_AUTH_SECRET;
const SITE = 'https://wheres.coffee';
// Le cron passe le 1er à 7 h UTC : le récap couvre le mois civil précédent.
const first = (month: string) => new Date(`${month}-01T07:00:00Z`);
const run = (month: string) => sendMonthlyRecaps(db, SECRET, SITE, first(month));

// En test comme en dev, sendMail écrit le mail (version texte) en console au lieu de l'envoyer.
const mails: { to: string; subject: string; text: string }[] = [];
vi.spyOn(console, 'info').mockImplementation((msg: string) => {
  const m = /^\[mail:dev\] à (\S+) — (.*)\n([\s\S]*)$/.exec(String(msg));
  if (m) mails.push({ to: m[1], subject: m[2], text: m[3] });
});
const sentTo = (id: string) => mails.filter((m) => m.to === `${id}@example.com`);

let db: Db;
const member = async (id: string, emailRecap = true) => {
  await seedUser(db, id);
  await db.update(s.user).set({ emailRecap }).where(eq(s.user.id, id));
};
const visit = (userId: string, cafeId: string, visitedOn: string, extra: Partial<typeof s.visits.$inferInsert> = {}) =>
  db.insert(s.visits).values({ id: `${userId}-${cafeId}-${visitedOn}`, userId, cafeId, visitedOn, createdAt: new Date(`${visitedOn}T10:00:00Z`), ...extra });
const tokenOf = (text: string) => decodeURIComponent(/\/fr\/desabonnement\/\?t=(\S+)/.exec(text)![1]);

beforeAll(async () => {
  db = await seedWorld(12);
  await db.update(s.cafes).set({ guidePublishedAt: new Date('2026-12-15T09:00:00Z') }).where(eq(s.cafes.id, 'k12')); // « Nouveau ! »
});

// Chaque test rejoue le job plusieurs fois (une quinzaine de requêtes D1 par membre) : délai large pour une machine chargée.
describe('récap du mois par e-mail', { timeout: 30_000 }, () => {
  it('inscrit avec visites : un mail aux chiffres réels du mois, et rien si on relance le job', async () => {
    await member('ana');
    await visit('ana', 'k1', '2026-12-05', { confirmation: 'confirmed', confirmedAt: new Date('2026-12-05T10:00:00Z') });
    await visit('ana', 'k2', '2026-12-12');
    await visit('ana', 'k3', '2026-11-28'); // mois d'avant : hors récap
    await evaluateBadges(db, 'ana', new Date('2026-12-12T10:00:00Z')); // stickers gagnés en décembre
    await db.insert(s.secretStickers).values({ userId: 'ana', stickerId: SCC.monQg, awardedAt: new Date('2026-12-12T10:00:00Z') });

    await Promise.all([run('2027-01'), run('2027-01')]); // deux passages en même temps : un seul envoi
    expect(await run('2027-01')).toBe(0);
    const [mail, ...others] = sentTo('ana');
    expect(others).toEqual([]);
    expect(mail.subject).toBe("Décembre en cafés · Where's Coffee?");
    expect(mail.text).toContain('2 cafés visités, dont 1 tamponné sur place.');
    expect(mail.text).toMatch(/stickers gagnés : .*First Sip.*1 sticker secret\./);
    expect(mail.text).toMatch(/(Encore \d+|Plus qu'un pas) pour .+\.\nVoir les cafés qui comptent : https:\/\/wheres\.coffee\/fr\/belgique\/liege\/\?/);
    expect(mail.text).toContain('- Café 12, Liège : https://wheres.coffee/fr/belgique/liege/cafe-12/');
    expect(mail.text).not.toMatch(/série/i);

    // Aucun secret nommé, ni obtenu ni à obtenir : ni identifiant, ni nom, ni explication.
    for (const [id, st] of Object.entries(SECRET_STICKERS)) {
      for (const needle of [id, st.name, st.message, ...Object.values(SECRET_I18N[id as keyof typeof SECRET_I18N].label), ...Object.values(SECRET_I18N[id as keyof typeof SECRET_I18N].explanation)]) {
        expect(mail.text).not.toContain(needle);
      }
    }
    // L'export du compte porte le consentement et la date du dernier envoi.
    expect((await exportAccount(db, 'ana'))!.profile).toMatchObject({ emailRecap: true, emailRecapSentAt: first('2027-01') });
  });

  it('non inscrit : aucun mail, même avec des visites', async () => {
    await member('bob', false);
    await visit('bob', 'k1', '2026-12-05');
    await run('2027-01');
    expect(sentTo('bob')).toEqual([]);
  });

  it('inscrit sans visite : un seul « ton passeport t’attend », puis plus rien avant une nouvelle visite', async () => {
    await member('cleo');
    await visit('cleo', 'k4', '2026-12-10', { retro: 'unknown' }); // un souvenir ajouté au passeport n'est pas une visite du mois
    await run('2027-01');
    await run('2027-02');
    await run('2027-03');
    expect(sentTo('cleo').map((m) => m.subject)).toEqual(["Ton passeport t'attend · Where's Coffee?"]);
    expect(sentTo('cleo')[0].text).toContain('Aucun café dans ton passeport en décembre.');

    await visit('cleo', 'k5', '2027-03-20');
    await run('2027-04'); // mars : une visite, donc un récap
    await run('2027-05'); // avril : plus rien, un seul rappel
    await run('2027-06');
    expect(sentTo('cleo').map((m) => m.subject)).toEqual(["Ton passeport t'attend · Where's Coffee?", "Mars en cafés · Where's Coffee?", "Ton passeport t'attend · Where's Coffee?"]);
  });

  it('désinscription par jeton : valide, elle coupe le récap ; falsifié, rien ne change', async () => {
    await member('dan');
    await member('eve');
    await visit('dan', 'k1', '2026-12-05');
    await run('2027-01');
    const token = tokenOf(sentTo('dan')[0].text);
    expect(token).toBe(await unsubscribeToken(SECRET, 'dan'));
    const recapOf = async (id: string) => (await db.select({ on: s.user.emailRecap }).from(s.user).where(eq(s.user.id, id)).get())!.on;

    const forged = [null, '', 'dan', 'dan.', `eve.${token.split('.')[1]}`, token.slice(0, -1) + (token.endsWith('0') ? '1' : '0'), await unsubscribeToken('autre-secret', 'dan')];
    for (const t of forged) expect(await unsubscribe(db, SECRET, t), String(t)).toBe(false);
    expect([await recapOf('dan'), await recapOf('eve')]).toEqual([true, true]);

    expect(await unsubscribe(db, SECRET, token)).toBe(true);
    expect([await recapOf('dan'), await recapOf('eve')]).toEqual([false, true]);
    await visit('dan', 'k2', '2027-01-10');
    await run('2027-02');
    expect(sentTo('dan')).toHaveLength(1); // plus aucun mail après la désinscription
  });

  it('gabarit : désinscription dans le pied et dans les en-têtes, texte échappé', () => {
    const url = 'https://wheres.coffee/fr/desabonnement/?t=u1.abc';
    const mail = recapMail({ month: 'avril', cafes: 1, confirmed: 0, stickers: ['Liège · Bronze'], secrets: 0, fresh: [{ name: 'Chez <Léa> & Co', city: 'Liège', href: 'https://wheres.coffee/fr/belgique/liege/lea/' }], passportUrl: 'https://wheres.coffee/fr/passport/', unsubscribeUrl: url });
    expect(mail.headers).toEqual({ 'List-Unsubscribe': `<${url}>`, 'List-Unsubscribe-Post': 'List-Unsubscribe=One-Click' });
    expect(mail.html).toContain(`<a href="${url}"`);
    expect(mail.html).toContain('Me désinscrire</a>');
    expect(mail.html).not.toContain("Ce n'est pas toi");
    expect(mail.html).not.toContain('<Léa>');
    expect(mail.text).toContain('\n1 café visité.\n');
    expect(mail.text).toContain('Ouvrir mon passeport : https://wheres.coffee/fr/passport/');
    expect(`${mail.html}${mail.text}`).not.toContain('—');
  });
});

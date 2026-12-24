// Guide de première ouverture, dans l'app seulement (écran : components/AppGuide.astro). Branché par native.ts, qui détient les plugins du téléphone.
// L'étape et la sortie vivent sous `wc:app:guide`, à part des autorisations et des alertes : couper le guide (lib/features.ts) ou le rejouer n'y change rien.
import { t } from '../lib/i18n';
import type { MessageKey } from '../lib/i18n';
import { go } from './screen';

export type Step = 'start' | 'explore' | 'passport' | 'collection' | 'alerts' | 'reminder' | 'finish';
export type Alerts = 'on' | 'refused' | 'precise' | 'offline' | 'none';
/** Ce que le téléphone sait faire. Une méthode absente : l'étape s'adapte ou disparaît, jamais de bouton inerte. */
export interface Phone {
  /** Position déjà permise ? Ne pose jamais la question. */
  located: () => Promise<boolean>;
  /** Pose la question d'iOS, si elle ne l'a jamais été. */
  askLocation?: () => Promise<boolean>;
  /** Notifications déjà permises ? Ne pose jamais la question. */
  notified: () => Promise<boolean>;
  alertsOn: () => Promise<boolean>;
  /** Programme les alertes et dit ce que le téléphone a vraiment gardé. */
  enableAlerts?: () => Promise<Alerts>;
  reminderOn: () => boolean;
  enableReminder?: () => Promise<boolean>;
  tap: () => void;
}

export const KEY = 'wc:app:guide';
const SEEN = 'wc:app:guide:vu'; // sessionStorage : une présentation par lancement, pas au retour d'une connexion
interface Saved { v: 1; step: Step; end?: 'fini' | 'passe' }
const read = (): Saved | null => { try { const s = JSON.parse(localStorage.getItem(KEY) ?? 'null'); return s?.v === 1 ? s : null; } catch { return null; } };

/** Les écrans accessibles sur ce téléphone. `located` à null : pas encore demandé, l'étape des alertes reste annoncée. */
export function stepsFor(p: { alerts: boolean; alertsOn: boolean; located: boolean | null; reminder: boolean; reminderOn: boolean }): Step[] {
  const extra: Step[] = p.alerts ? (p.located !== false && !p.alertsOn ? ['alerts'] : []) : p.reminder && !p.reminderOn ? ['reminder'] : [];
  return ['start', 'explore', 'passport', 'collection', ...extra, 'finish'];
}

/** À présenter ? Première ouverture ordinaire, sur l'accueil nu. Un membre ou une app déjà utilisée le trouve dans Moi. */
export function isDue(o: { path: string; member: boolean; keys: string[]; saved: Pick<Saved, 'end'> | null; shown: boolean }): boolean {
  if (!/^\/[a-z]{2}\/$/.test(o.path) || o.member || o.shown || o.saved?.end) return false;
  return o.saved !== null || !o.keys.some((k) => (k.startsWith('wc:app:') && k !== KEY) || k === 'wc:intro:v1:seen');
}

/** Le téléphone peut ne jamais répondre (localisation coupée pour tout l'appareil) : avec un seul bouton, il ne faut pas rester là. */
const PATIENCE = 30_000;
const within = <T,>(job: Promise<T>, otherwise: T) => Promise.race([job.catch(() => otherwise), new Promise<T>((r) => setTimeout(() => r(otherwise), PATIENCE))]);

const root = () => document.documentElement;
let open: { back: () => boolean } | null = null;
/** Bouton retour d'Android : l'étape d'avant. Faux : au premier écran, ou guide fermé. */
export const guideBack = () => open?.back() ?? false;

/** `keys` : ce que l'app gardait déjà à l'ouverture, avant que l'intro n'y écrive. native.ts pose `data-guide` d'ici là : la question sur la mesure
 *  d'audience attend « wc:guide-end » (analytics.ts). */
export function initGuide(phone: Phone, launchUrl: () => Promise<string | null>, keys: string[]) {
  const release = () => { delete root().dataset.guide; document.dispatchEvent(new Event('wc:guide-end')); };
  const dlg = document.querySelector<HTMLDialogElement>('dialog[data-guide]');
  if (!dlg) return release();
  document.addEventListener('click', (e) => { if ((e.target as Element).closest('[data-guide-replay]')) start(dlg, phone, true); });
  let shown = true;
  try { shown = sessionStorage.getItem(SEEN) !== null; } catch { /* stockage refusé : on ne présente rien */ }
  const member = Boolean(document.querySelector<HTMLMetaElement>('meta[name="wc-me"]')?.content);
  if (!isDue({ path: location.pathname + location.search + location.hash, member, keys, saved: read(), shown })) return release();
  dlg.addEventListener('close', release, { once: true });
  Promise.all([launchUrl().catch(() => null), introOver()]).then(([entrant]) => {
    // Un lien entrant, un raccourci ou une notification mène ailleurs : le guide attend la prochaine ouverture.
    if (entrant || !/^\/[a-z]{2}\/$/.test(location.pathname) || document.querySelector('dialog[open], :popover-open')) return release();
    sessionStorage.setItem(SEEN, '1');
    start(dlg, phone, false);
  });
}

/** L'intro du site (Android ; sur iPhone, la coque la joue par-dessus) passe d'abord, « Passer » compris. */
const introOver = () => new Promise<void>((done) => {
  const intro = (window as unknown as { __wcIntro?: { over?: boolean } }).__wcIntro;
  if (!intro || intro.over) return done();
  document.addEventListener('wc:intro-end', () => done(), { once: true });
  setTimeout(done, 6000);
});

async function start(dlg: HTMLDialogElement, phone: Phone, replay: boolean) {
  if (open || dlg.open) return;
  const lang = root().lang, say = (k: string, vars = {}) => t(lang, `guide.${k}` as MessageKey, vars);
  const q = <T extends HTMLElement>(s: string) => dlg.querySelector<T>(s)!;
  const main = q<HTMLButtonElement>('[data-guide-go]'), other = q<HTMLButtonElement>('[data-guide-other]'), backBtn = q<HTMLButtonElement>('[data-guide-back]');
  const skip = q<HTMLButtonElement>('[data-guide-skip]'), note = q('[data-guide-note]'), meter = q('[data-guide-meter]');
  const member = Boolean(document.querySelector<HTMLMetaElement>('meta[name="wc-me"]')?.content);
  const life = new AbortController(), signal = life.signal;
  const saved = replay ? null : read();
  let step: Step = saved?.step ?? 'start', busy = false, turn = 0, located: boolean | null = null, alertsOn = false, near = false, visited = false, asked = false, notified = false, since = 0;
  /** Ce que fait le bouton principal. `locate` et `notify` ouvrent la demande du téléphone : ces écrans n'ont qu'un bouton, sans « Passer » (consigne d'Apple). */
  let action: 'next' | 'locate' | 'notify' | 'enable' | 'remind' | 'finish' = 'next';
  open = { back: () => false }; // pris tout de suite : un double appui n'en monte pas deux

  const save = (end?: Saved['end']) => { if (!replay) try { localStorage.setItem(KEY, JSON.stringify({ v: 1, step, end })); } catch { /* stockage refusé */ } };
  const steps = () => stepsFor({ alerts: Boolean(phone.enableAlerts), alertsOn: alertsOn && step !== 'alerts', located, reminder: Boolean(phone.enableReminder), reminderOn: phone.reminderOn() && step !== 'reminder' });
  const buttons = (does: typeof action, a: string, b?: string) => {
    action = does;
    main.textContent = say(a);
    other.hidden = !b;
    if (b) other.textContent = say(b);
    skip.hidden = does === 'locate' || does === 'notify' || (step === 'finish' && !replay);
  };

  /** Alertes : si la demande du téléphone suit, « Continuer » seul. Déjà permises, rien ne suit : c'est un vrai choix, avec « Plus tard ». */
  const offer = () => { note.textContent = ''; if (notified) buttons('enable', 'alerts.go', 'later'); else buttons('notify', 'next'); };
  /** L'état réel, une fois la demande passée. Un refus n'a pas d'écran : on avance. */
  const answer = (a: Exclude<Alerts, 'refused'>) => {
    buttons('next', 'next', a === 'offline' || a === 'precise' ? 'retry' : undefined);
    note.textContent = say(`alerts.${a === 'on' ? 'done' : a}`);
  };
  const show = (dir: 1 | -1 | 0) => {
    turn++;
    since = performance.now();
    if (located === null && step !== 'start' && step !== 'explore') located = false; // étape passée ou reprise plus loin : sans accord, pas d'alertes
    if (!steps().includes(step)) step = 'finish';
    const list = steps();
    for (const s of dlg.querySelectorAll<HTMLElement>('[data-guide-step]')) s.hidden = s.dataset.guideStep !== step;
    meter.textContent = say('progress', { n: list.indexOf(step) + 1, total: list.length });
    backBtn.hidden = step === 'start';
    note.textContent = '';
    if (step === 'start') buttons('next', 'start.go');
    else if (step === 'explore') {
      buttons(!located && phone.askLocation && !asked ? 'locate' : 'next', 'next');
      if (located) note.textContent = say('explore.on'); else if (action === 'next') note.textContent = say('explore.off');
    } else if (step === 'passport') {
      const button = located ? 'J’y suis' : 'J’y suis allé'; // ce que dira vraiment la fiche (CafeActions)
      q('[data-guide-passport]').textContent = say('passport.body', { button });
      q('[data-guide-gesture]').textContent = button;
      buttons('next', 'passport.go');
      phone.tap();
    } else if (step === 'alerts') offer();
    else if (step === 'reminder') buttons('remind', 'reminder.go', 'later');
    else if (step === 'finish') buttons('finish', visited ? 'finish.go_member' : 'finish.go');
    else buttons('next', 'next');
    save();
    const view = q(`[data-guide-step="${step}"]`);
    q('[data-guide-body]').scrollTop = 0;
    view.querySelector<HTMLElement>('h2')!.focus({ preventScroll: true });
    if (dir && !matchMedia('(prefers-reduced-motion: reduce)').matches) view.animate({ translate: [`${dir * 24}px 0`, '0 0'], clipPath: [dir > 0 ? 'inset(0 0 0 100%)' : 'inset(0 100% 0 0)', 'inset(0)'] }, { duration: 180, easing: 'cubic-bezier(0.2, 0, 0, 1)' });
  };
  const move = (d: 1 | -1) => { const l = steps(); const to = l[l.indexOf(step) + d]; if (!to) return false; step = to; show(d); return true; };
  const end = (how: 'fini' | 'passe', href?: string) => { save(how); dlg.close(); if (href) go(href); };
  const explorer = `/${lang}/explore/`;

  /** Une demande à la fois. Si l'on a changé d'étape entre-temps, la réponse ne déplace plus rien. */
  const once = async (job: () => Promise<(() => void) | void>) => {
    if (busy) return;
    busy = true;
    main.setAttribute('aria-busy', 'true');
    const at = turn;
    let then: (() => void) | void = undefined;
    try { then = await job(); } catch { then = () => { move(1); }; } // la coque a échoué : on ne bloque personne
    busy = false;
    main.removeAttribute('aria-busy');
    if (at === turn && dlg.open) then?.();
  };

  const enable = () => once(async () => {
    const a = await within<Alerts>(phone.enableAlerts!(), 'offline');
    notified = await phone.notified();
    return () => { if (a === 'refused') move(1); else answer(a); };
  });
  main.addEventListener('click', () => {
    if (busy || performance.now() - since < 250) return; // le bouton garde sa place d'un écran à l'autre : un double appui n'en saute pas un
    if (action === 'locate') void once(async () => {
      located = near = await within(phone.askLocation!(), false);
      asked = true;
      return () => { move(1); }; // accordée ou refusée : la suite, sans insister
    });
    else if (action === 'notify' || action === 'enable') void enable();
    else if (action === 'remind') void once(async () => {
      const ok = await phone.enableReminder!();
      return () => { note.textContent = say(ok ? 'reminder.done' : 'alerts.refused'); buttons('next', 'next'); };
    });
    else if (action === 'finish') {
      // Position accordée pendant le guide : Explorer s'ouvre trié par distance. Elle reste sur l'appareil.
      if (near) void import('../lib/locate').then(({ locate }) => locate()).then((pos) => { sessionStorage.setItem('wc:near', JSON.stringify(pos)); document.dispatchEvent(new Event('wc:near')); }).catch(() => {});
      end('fini', explorer);
    } else move(1);
  }, { signal });
  // « Plus tard » : rien n'est demandé ni programmé. « Réessayer » : la demande du téléphone est déjà passée.
  other.addEventListener('click', () => { if (step === 'alerts' && action === 'next') void enable(); else move(1); }, { signal });
  backBtn.addEventListener('click', () => { move(-1); }, { signal });
  skip.addEventListener('click', () => (replay ? dlg.close() : end('passe', explorer)), { signal });
  dlg.addEventListener('cancel', (e) => { e.preventDefault(); move(-1); }, { signal });
  document.addEventListener('astro:after-swap', () => dlg.close(), { signal }); // lien entrant ou connexion : il mène à sa page, le guide reprendra
  // De retour des réglages du téléphone : on relit, sans rien redemander.
  document.addEventListener('visibilitychange', async () => {
    if (document.visibilityState === 'hidden' || busy) return;
    const at = turn, was = located, now = await phone.located(), on = await phone.alertsOn(), ok = await phone.notified();
    if (at !== turn || !dlg.open) return;
    alertsOn = on;
    notified = ok;
    if (now) located = true; else if (was) located = false;
    if (step === 'explore' && located !== was) show(0);
    if (step === 'alerts') { if (on) answer('on'); else offer(); }
  }, { signal });
  dlg.addEventListener('close', () => { life.abort(); open = null; }, { once: true });

  dlg.querySelectorAll<HTMLElement>('[data-guide-guest], [data-guide-login]').forEach((el) => { el.hidden = member; });
  skip.textContent = say(replay ? 'close' : 'skip');
  // La coque répond en quelques millisecondes ; si elle se tait, le guide s'ouvre quand même.
  const state = Promise.all([phone.located(), phone.alertsOn(), phone.notified()]).then(([l, a, n]) => { if (l) located = true; alertsOn = a; notified = n; }).catch(() => {});
  await Promise.race([state, new Promise((r) => setTimeout(r, 400))]);
  dlg.showModal();
  open = { back: () => move(-1) };
  show(0);
  guideFacts(member).then((f) => {
    if (!dlg.open) return;
    visited = f.visited;
    const [only, ...more] = f.cities;
    q('[data-guide-city]').textContent = only && !more.length ? only.name : say('explore.tag');
    q('[data-guide-cities]').replaceChildren(...f.cities.map((c) => {
      const li = document.createElement('li'), label = say('finish.count', { count: c.n, city: c.name });
      if (!more.length) li.textContent = label;
      else { const a = document.createElement('a'); a.href = c.path; a.textContent = label; a.addEventListener('click', () => save('fini')); li.appendChild(a); }
      return li;
    }));
    if (step === 'finish') buttons('finish', visited ? 'finish.go_member' : 'finish.go');
  }).catch(() => { /* hors ligne : l'écran final se passe des chiffres */ });
}

interface Listed { id: string; citySlug: string; countrySlug: string; cityName: string }
/** Les villes et leurs adresses, une fois chacune. */
export function citiesOf(cafes: Listed[]) {
  const seen = new Set<string>(), by = new Map<string, { name: string; path: string; n: number }>();
  for (const c of cafes) {
    if (seen.has(c.id)) continue;
    seen.add(c.id);
    const city = by.get(c.citySlug) ?? { name: c.cityName, path: `/${root().lang}/${c.countrySlug}/${c.citySlug}/`, n: 0 };
    city.n++;
    by.set(c.citySlug, city);
  }
  return [...by.values()].sort((a, b) => b.n - a.n);
}
async function guideFacts(member: boolean) {
  const [list, mine] = await Promise.all([
    fetch('/api/cafes.json').then((r) => r.json() as Promise<{ cafes: Listed[] }>),
    member ? fetch('/api/proximite.json').then((r) => r.json() as Promise<{ cafes: Record<string, { seen?: boolean }> }>).catch(() => null) : null,
  ]);
  return { cities: citiesOf(list.cafes), visited: Object.values(mine?.cafes ?? {}).some((c) => c.seen) };
}

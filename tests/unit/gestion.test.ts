import { expect, it } from 'vitest';
import { when } from '../../src/lib/gestion';
import { cells, says } from '../../src/lib/gestion-contributions';

const files = import.meta.glob<string>(['../../src/pages/\\[lang\\]/profil/gestion/**/*', '../../src/pages/api/gestion/**/*'], { query: '?raw', import: 'default', eager: true });

// Un module ajouté plus tard sans garde serait ouvert à qui devine son adresse : chaque page et chaque route de l'espace appelle requireAdmin.
it('toutes les pages et routes de gestion exigent le rôle administrateur', () => {
  expect(Object.keys(files).length).toBeGreaterThanOrEqual(6);
  for (const [f, src] of Object.entries(files)) expect(f.endsWith('.astro') ? src.split('---')[1] : src, f).toMatch(/\brequireAdmin\((Astro|ctx)\)/);
});

it('heures et jours comme on les écrit : « Lundi : 9 h–12 h 30 »', () => {
  const p = { kind: 'hours' as const, days: { 0: [{ opens: '09:00', closes: '17:00' }] } };
  expect(says('hours', 'lundi : 09:00-12:30 et 14:00-00:00 ; mardi : fermé')).toBe('Lundi : 9\u202Fh–12\u202Fh\u202F30 et 14\u202Fh–minuit ; mardi : fermé');
  expect(says('exception', '2026-12-24 : 08:30-15:00')).toBe('24/12/2026 : 8\u202Fh\u202F30–15\u202Fh');
  expect(cells('hours', p, { label: 'dimanche', before: 'fermé', after: '09:00-17:00' })).toEqual({ label: 'Dimanche', before: 'fermé', after: '9\u202Fh–17\u202Fh', changed: true });
  expect(when(new Date('2026-12-24T08:05:00Z'))).toMatch(/ 9\u202Fh\u202F05$/);
});

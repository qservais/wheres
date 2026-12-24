import { expect, it } from 'vitest';

const files = import.meta.glob<string>(['../../src/pages/\\[lang\\]/profil/gestion/**/*', '../../src/pages/api/gestion/**/*'], { query: '?raw', import: 'default', eager: true });

// Un module ajouté plus tard sans garde serait ouvert à qui devine son adresse : chaque page et chaque route de l'espace appelle requireAdmin.
it('toutes les pages et routes de gestion exigent le rôle administrateur', () => {
  expect(Object.keys(files).length).toBeGreaterThanOrEqual(6);
  for (const [f, src] of Object.entries(files)) expect(f.endsWith('.astro') ? src.split('---')[1] : src, f).toMatch(/\brequireAdmin\((Astro|ctx)\)/);
});

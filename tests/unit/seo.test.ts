import { describe, expect, it } from 'vitest';
import { cafeDescription, cafeTitle } from '../../src/lib/seo';
import { tagsOf } from '../../scripts/seed-liege.mjs';
import candidats from '../../data/liege/candidats.json';

// Tous les cafés du seed, tels que le seed les écrit en base (nom, tags, quartier, adresse, texte de la rédaction).
const seed = candidats.map((c) => ({ name: c.nom, tags: tagsOf(c) as string[], quartier: c.quartier, address: c.adresse, editorialFr: c.resume_factuel, specialties: c.specialites }));

describe('fiche café : title et meta description', () => {
  it('title sous 60 caractères hors marque, antennes comprises, unique par café', () => {
    const titles = seed.map((c) => cafeTitle(c.name, c.tags, 'Liège'));
    for (const t of titles) expect(t.length, t).toBeLessThan(60);
    expect(new Set(titles).size).toBe(seed.length);
    expect(cafeTitle('Constantin Café #2 (rue de la Cathédrale)', ['specialty'], 'Liège')).toBe('Constantin Café #2, rue de la Cathédrale : café à Liège');
    expect(cafeTitle('Grain', ['specialty', 'matcha'], 'Liège')).toBe('Grain : coffee shop à Liège');
    expect(cafeTitle('La Caféière', ['torrefaction'], 'Liège')).toBe('La Caféière : torréfacteur à Liège');
  });

  it('description : nom, attribut, quartier, adresse, 155 caractères au plus, jamais de mot tronqué', () => {
    for (const c of seed) {
      const d = cafeDescription(c, 'Liège');
      expect(d.length, d).toBeLessThanOrEqual(155);
      expect(d.startsWith(`${c.name} : `), d).toBe(true);
      expect(d, d).toContain(`dans le quartier ${c.quartier}, ${c.address}.`);
      // Le dernier mot est un mot entier du texte de la rédaction (ou de l'adresse quand rien d'autre ne tient).
      const last = d.replace(/…$/, '').split(' ').pop()!;
      const words = `${c.address}. ${c.editorialFr}`.replace(/\s+/g, ' ').split(' ').map((w) => w.replace(/[,;:]+$/, ''));
      expect(words, d).toContain(last);
    }
  });

  it('sans quartier ni attribut ni texte : la ville, « café », et rien d’inventé', () => {
    expect(cafeDescription({ name: 'X', tags: [], quartier: null, address: 'Rue Y 1', editorialFr: null, specialties: ['matcha'] }, 'Liège')).toBe('X : café à Liège, Rue Y 1.');
    // « Wi-Fi annoncé » ne décrit pas le lieu : l'attribut suivant, sinon « café ».
    expect(cafeDescription({ name: 'X', tags: ['teletravail', 'brunch'], quartier: null, address: 'Rue Y 1', editorialFr: null, specialties: [] }, 'Liège')).toBe('X : brunch à Liège, Rue Y 1.');
    expect(cafeDescription({ name: 'X', tags: ['teletravail'], quartier: null, address: 'Rue Y 1', editorialFr: null, specialties: [] }, 'Liège')).toBe('X : café à Liège, Rue Y 1.');
  });
});

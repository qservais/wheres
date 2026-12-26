import { describe, expect, it } from 'vitest';
import { backLabel } from '../../src/scripts/context-back.js';

const here = 'https://wheres.coffee/fr/belgique/liege/balio-cafe/';
const city = { path: '/fr/belgique/liege/', name: 'Liège' };

describe('backLabel', () => {
  it('rubriques internes connues', () => {
    expect(backLabel('https://wheres.coffee/fr/explore/?q=matcha', here, city)).toBe('Explorer');
    expect(backLabel('https://wheres.coffee/fr/carte/', here, city)).toBe('Carte');
    expect(backLabel('https://wheres.coffee/fr/passport/', here, city)).toBe('Passeport');
    expect(backLabel('https://wheres.coffee/fr/belgique/liege/', here, city)).toBe('Liège');
    expect(backLabel('https://wheres.coffee/fr/belgique/liege/8grams-store/', here, city)).toBe('Café précédent');
    expect(backLabel('https://wheres.coffee/fr/belgique/liege/quartier/centre-carre/', here, city)).toBe('Quartier');
    expect(backLabel('https://wheres.coffee/fr/belgique/liege/quartier/centre-carre/', 'https://wheres.coffee/fr/belgique/liege/quartier/outremeuse/', city)).toBe('Quartier');
  });
  it('pas de provenance sûre : autre site, accès direct, route inconnue, la fiche elle-même', () => {
    expect(backLabel('https://www.google.com/', here, city)).toBeNull();
    expect(backLabel('', here, city)).toBeNull();
    expect(backLabel('https://wheres.coffee/fr/connexion/?next=x', here, city)).toBeNull();
    expect(backLabel('https://wheres.coffee/fr/belgique/liege/balio-cafe/?visite=declared', here, city)).toBeNull();
    expect(backLabel('https://wheres.coffee.evil.test/fr/explore/', here, city)).toBeNull();
    expect(backLabel('https://wheres.coffee/fr/belgique/liege/balio-cafe/revendiquer/', here, city)).toBeNull();
  });
  it('sous-pages du carnet : provenance journal / fiche café, repli page parente', () => {
    const journal = 'https://wheres.coffee/fr/passport/journal/';
    const parent = { path: '/fr/passport/', name: 'Passeport' };
    expect(backLabel('https://wheres.coffee/fr/passport/', journal, parent)).toBe('Passeport');
    expect(backLabel('https://wheres.coffee/fr/belgique/liege/balio-cafe/', journal, parent)).toBe('Café');
    expect(backLabel('https://wheres.coffee/fr/passport/journal/', 'https://wheres.coffee/fr/passport/planche/', parent)).toBe('Journal');
  });
});

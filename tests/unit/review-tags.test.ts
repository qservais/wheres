import { describe, expect, it } from 'vitest';
import { REVIEW_TAGS, tagsFor } from '../../src/domain/reviews';

const FOOD = ['espresso', 'filtre', 'matcha', 'brunch', 'lunch', 'patisseries', 'vegetal'];
const served = (items: string[], tags: string[] = []) => tagsFor({
  menu: items.length ? { source_url: '', source_type: 'site', retrieved_at: '', sections: [{ name: 'Carte', items: items.map((name) => ({ name, price: null, note: null })) }] } : null, tags,
}).filter((t) => FOOD.includes(t));

describe('pastilles d’avis : seulement ce que le café sert', () => {
  it('rien de connu : aucune pastille ; sinon le lieu et le pratique suivent', () => {
    expect(tagsFor({ menu: null, tags: ['specialty', 'terrasse'] })).toEqual([]);
    expect(tagsFor({ menu: null, tags: ['matcha'] })).toEqual(REVIEW_TAGS.filter((t) => t === 'matcha' || !FOOD.includes(t)));
  });
  it('le menu fait foi, accents et variantes compris', () => {
    expect(served(['Expresso', 'Hot Drip V60', 'Matcha Latte', 'Gâteau du jour', 'Quiche végé']).sort()).toEqual(['espresso', 'filtre', 'lunch', 'matcha', 'patisseries', 'vegetal']);
  });
  it('un lait végétal ou un « Tiramisu Latte » ne sont pas à manger', () => {
    expect(served(['Lait végétal (avoine, coco)', 'Tiramisu Latte'])).toEqual([]);
  });
  it('un attribut vérifié vaut preuve', () => {
    expect(served([], ['matcha', 'patisserie', 'specialty']).sort()).toEqual(['matcha', 'patisseries']);
  });
});

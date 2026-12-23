import { describe, expect, it } from 'vitest';
import type { BadgeInfo, Progress } from '../../src/domain/badges';
import { reachHref, withinReach } from '../../src/lib/sticker-collection';

const I = (family: BadgeInfo['family'], name: string, citySlug?: string): BadgeInfo => ({ name, description: name, family, citySlug, city: citySlug && 'Liège' });
const P = (current: number, target: number): Progress => ({ current, target });
const published = new Set(['liege']);

describe('À portée de main', () => {
  const info: Record<string, BadgeInfo> = {
    'bronze:liege': I('ville', 'Bronze', 'liege'),
    'argent:liege': I('ville', 'Argent', 'liege'),
    'quartier:liege:outremeuse': I('quartier', 'Outremeuse', 'liege'),
    'bronze:namur': I('ville', 'Bronze', 'namur'),
    'one-more': I('avis', 'One More Coffee?'),
    'first-sip': I('voyage', 'First Sip'),
  };
  const progress: Record<string, Progress> = {
    'bronze:liege': P(3, 5), 'argent:liege': P(3, 10), 'quartier:liege:outremeuse': P(1, 2),
    'bronze:namur': P(4, 5), 'one-more': P(9, 10), 'first-sip': P(1, 1),
  };

  it('famille éditoriale d’abord, puis le moins de pas restants ; déterministe', () => {
    const a = withinReach(progress, info, new Set(), published);
    expect(a?.id).toBe('bronze:liege'); // ville avant quartier/avis, 2 restants < 7 ; Namur non publiée
    expect(withinReach(progress, { ...info }, new Set(), published)).toEqual(a);
  });

  it('jamais un objectif obtenu, inactif (ville non publiée), boutique ou sans progression', () => {
    const held = new Set(['bronze:liege', 'argent:liege']);
    expect(withinReach(progress, info, held, published)?.id).toBe('quartier:liege:outremeuse');
    const shop = { x: I('boutique', 'Shop') };
    expect(withinReach({ x: P(1, 2) }, shop, new Set(), published)).toBeUndefined();
    expect(withinReach({ 'bronze:liege': P(0, 5) }, info, new Set(), published)).toBeUndefined();
    // Un secret n'est jamais dans `info` (BADGE_RULES) : impossible à proposer.
    expect(withinReach({ 'secret-x': P(1, 2) }, info, new Set(), published)).toBeUndefined();
  });

  it('état fini : rien à proposer', () => {
    expect(withinReach(progress, info, new Set(Object.keys(info)), published)).toBeUndefined();
    expect(withinReach({}, {}, new Set(), published)).toBeUndefined();
  });

  it('jamais un objectif hors d’atteinte dans le guide d’aujourd’hui (une seule ville publiée, pas assez de cafés)', () => {
    const far = { 'new-city': { ...I('voyage', 'Nouvelle ville'), out: true as const }, 'one-more': info['one-more'] };
    expect(withinReach({ 'new-city': P(1, 2), 'one-more': P(9, 10) }, far, new Set(), published)?.id).toBe('one-more'); // voyage passerait avant avis
    expect(withinReach({ 'new-city': P(1, 2) }, far, new Set(), published)).toBeUndefined();
  });

  it('lien ciblé : quartier et thème filtrent la ville, sinon Explorer', () => {
    const c = new Map([['liege', 'belgique']]);
    expect(reachHref('quartier:liege:outremeuse', info['quartier:liege:outremeuse'], 'fr', c).href).toBe('/fr/belgique/liege/?q=Outremeuse&nonvisites=1#toutes');
    expect(reachHref('theme:liege:brunch', I('theme', 'Brunch', 'liege'), 'fr', c).href).toBe('/fr/belgique/liege/?tag=brunch&nonvisites=1#toutes');
    expect(reachHref('one-more', info['one-more'], 'fr', c)).toEqual({ href: '/fr/explore/', filtered: false });
  });
});

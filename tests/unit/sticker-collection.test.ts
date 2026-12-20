import { describe, expect, it } from 'vitest';
import { nextSticker, stickerName } from '../../src/lib/sticker-collection';
import type { BadgeInfo } from '../../src/domain/badges';

const info: Record<string, BadgeInfo> = {
  'first-sip': { name: 'First Sip', description: '', family: 'voyage' },
  'argent:liege': { name: 'Argent', description: '', family: 'ville', city: 'Liège', citySlug: 'liege' },
  'theme:liege:matcha': { name: 'Matcha', description: '', family: 'theme', city: 'Liège', citySlug: 'liege' },
  'theme:liege:brunch': { name: 'Brunch', description: '', family: 'theme', city: 'Liège', citySlug: 'liege' },
};

describe('nextSticker', () => {
  it('prend le plus avancé non obtenu, puis le moins de cafés restants', () => {
    const progress = { 'first-sip': { current: 1, target: 1 }, 'argent:liege': { current: 7, target: 10 }, 'theme:liege:matcha': { current: 5, target: 10 }, 'theme:liege:brunch': { current: 14, target: 20 } };
    expect(nextSticker(progress, info, new Set(['first-sip']))?.id).toBe('argent:liege');
    // 7/10 et 14/20 : même part, 3 cafés restants contre 6.
    expect(nextSticker(progress, info, new Set(['first-sip', 'argent:liege']))?.id).toBe('theme:liege:brunch');
  });
  it('rien quand tout est obtenu', () => {
    expect(nextSticker({ 'first-sip': { current: 1, target: 1 } }, { 'first-sip': info['first-sip'] }, new Set(['first-sip']))).toBeUndefined();
  });
  it('nomme les paliers avec leur ville', () => {
    expect(stickerName(info['argent:liege'])).toBe('Liège · Argent');
    expect(stickerName(info['theme:liege:matcha'])).toBe('Matcha');
  });
});

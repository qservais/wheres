import { describe, expect, it } from 'vitest';
import { MESSAGES, t, UI_LANGS } from '../../src/lib/i18n';
import { STICKER_LABELS } from '../../src/lib/sticker-labels';
import { STICKERS, stickerArt, stickerLabel } from '../../src/lib/stickers';
import { SECRET_STICKERS } from '../../src/secret/scc/catalog';
import { SECRET_I18N } from '../../src/secret/scc/i18n';

describe('i18n V7', () => {
  it('chaque clé existe, non vide, dans les 4 langues', () => {
    const keys = Object.keys(MESSAGES.fr);
    expect(keys.filter((k) => !k.startsWith('contrib.'))).toHaveLength(136);
    for (const l of UI_LANGS) {
      expect(Object.keys(MESSAGES[l]).sort()).toEqual([...keys].sort());
      for (const k of keys) expect(MESSAGES[l][k as keyof typeof MESSAGES.fr].trim(), `${l} ${k}`).not.toBe('');
    }
  });

  it('pluriels ICU et variables', () => {
    expect(t('fr', 'coffee.count', { count: 1 })).toBe('1 café');
    expect(t('fr', 'coffee.count', { count: 0 })).toBe('0 café');
    expect(t('en', 'coffee.count', { count: 0 })).toBe('0 coffee shops');
    expect(t('nl', 'challenge.remaining_cafes', { count: 3 })).toBe('Nog 3 cafés');
    expect(t('es', 'sticker.count', { count: 1 })).toBe('1 pegatina');
    expect(t('en', 'location.count', { count: 1200 })).toBe('1,200 locations');
    expect(t('de', 'nav.me')).toBe(MESSAGES.fr['nav.me']); // langue non préparée : français
  });

  it('chaque sticker public a 4 libellés ; le français historique est inchangé', () => {
    expect(Object.keys(STICKER_LABELS).sort()).toEqual(STICKERS.map((s) => s.id).sort());
    for (const s of STICKERS) {
      for (const l of UI_LANGS) expect(STICKER_LABELS[s.id][l], `${s.id} ${l}`).toBeTruthy();
      expect(stickerLabel(s.id, 'fr')).toBe(s.name);
      expect(stickerLabel(s.id, 'nl')).toBe(STICKER_LABELS[s.id].nl);
      expect(stickerArt(s.id, 'fr')).toBe(`/brand/${s.file}`);
      expect(stickerArt(s.id, 'es')).toBe(`/brand/${s.file.replace('stickers/', 'stickers/intl/')}`);
    }
  });

  it('chaque secret a 4 libellés et 4 explications', () => {
    expect(Object.keys(SECRET_I18N).sort()).toEqual(Object.keys(SECRET_STICKERS).sort());
    for (const { label, explanation } of Object.values(SECRET_I18N)) {
      for (const l of UI_LANGS) expect(label[l] && explanation[l]).toBeTruthy();
    }
  });
});

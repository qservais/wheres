import { createHash } from 'node:crypto';
import { expect, it } from 'vitest';
import { SPRITE } from '../../src/lib/sprite';

const [svg] = Object.values(import.meta.glob('/public/brand/icons/sprite.svg', { query: '?raw', import: 'default', eager: true })) as string[];

it('planche d’icônes modifiée : son empreinte change dans src/lib/sprite.ts', () => {
  const v = createHash('sha256').update(svg).digest('hex').slice(0, 8);
  expect(SPRITE).toBe(`/brand/icons/sprite.svg?v=${v}`);
});

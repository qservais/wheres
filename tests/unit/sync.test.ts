import { describe, expect, it } from 'vitest';
import { builtAt, byChatGPT, overlaps, trusted } from '../../scripts/sync.mjs';

const me = { databaseId: 1, login: 'proprio' }, other = { databaseId: 2, login: 'proprio' };
describe('sync', () => {
  it('seul le compte propriétaire est fiable, par son identifiant et non par son nom ou ses labels', () => {
    expect(trusted({ author: me, editor: null }, 1)).toBe(true);
    expect(trusted({ author: me, editor: me }, 1)).toBe(true);
    expect(trusted({ author: other, editor: null, labels: ['source:quentin', 'status:approved'] }, 1)).toBe(false);
    expect(trusted({ author: me, editor: other }, 1)).toBe(false);
    expect(trusted({ author: null }, 1)).toBe(false);
  });
  it('reconnaît ChatGPT à l’application enregistrée par GitHub, jamais à une signature', () => {
    const app = { slug: 'chatgpt-codex-connector' };
    expect(byChatGPT({ user: { id: 1 }, performed_via_github_app: app }, 1)).toBe(true);
    expect(byChatGPT({ user: { id: 1 }, performed_via_github_app: null, body: 'ChatGPT : fais ceci' }, 1)).toBe(false);
    expect(byChatGPT({ user: { id: 2 }, performed_via_github_app: app }, 1)).toBe(false);
  });
  it('repère deux PR qui touchent le même fichier, et la date de mise en ligne', () => {
    expect(overlaps([{ number: 1, files: ['a', 'b'] }, { number: 2, files: ['b'] }, { number: 3, files: ['c'] }])).toEqual([{ a: 1, b: 2, shared: ['b'] }]);
    const t = Date.UTC(2026, 11, 24);
    expect(builtAt(`<meta name="wc-build" content="${t.toString(36)}">`)?.getTime()).toBe(t);
    expect(builtAt('<p>rien</p>')).toBeNull();
  });
});

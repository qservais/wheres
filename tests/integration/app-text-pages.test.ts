import { expect, it } from 'vitest';
import { textPage } from '../../src/lib/text-page';
import { GET } from '../../src/pages/api/pages/[page].json';

const HTML = `<body><p>Hors page</p><article class="prose wrap"><h1>Politique</h1><p class="updated">Mise à jour : 24 décembre 2026</p>
  <h2 id="mesure">Cookies &amp; mesure</h2><p id="amis">Lire <a href="/fr/methode/?a=1&amp;b=2">notre&nbsp;méthode</a>,
    <strong>vraiment</strong>, ou <code>wc_like</code>.<br />Fin.</p>
  <ul><li>Un</li><li>Deux <em>fois</em></li></ul>
  <table><caption class="visually-hidden">Horaires</caption><thead><tr><th>Données</th><th>But</th></tr></thead><tbody><tr><th scope="row">Mardi</th><td><span class="slot">8 h</span><span class="slot">13 h</span></td></tr></tbody></table>
  <p><strong data-consent-state>Sans JavaScript, rien.</strong> Tu peux changer d’avis.</p><p class="mesure"><button>Refuser</button> <button>Accepter</button></p>
</article><script>non()</script></body>`;

it('la page devient des blocs, texte et liens intacts, sans rien du dehors', async () => {
  expect(await textPage(new Response(HTML))).toEqual({
    title: 'Politique', updated: 'Mise à jour : 24 décembre 2026',
    blocks: [
      { type: 'heading', id: 'mesure', spans: [{ text: 'Cookies & mesure' }] },
      { type: 'text', id: 'amis', spans: [{ text: 'Lire ' }, { text: 'notre\u00a0méthode', href: '/fr/methode/?a=1&b=2' }, { text: ', ' }, { text: 'vraiment', strong: true }, { text: ', ou ' }, { text: 'wc_like', code: true }, { text: '. Fin.' }] },
      { type: 'list', items: [[{ text: 'Un' }], [{ text: 'Deux ' }, { text: 'fois', em: true }]] },
      { type: 'table', caption: 'Horaires', head: ['Données', 'But'], rows: [[[{ text: 'Mardi' }], [{ text: '8 h, 13 h' }]]] },
      { type: 'text', spans: [{ text: 'Tu peux changer d’avis.' }] },
      { type: 'consent' },
    ],
  });
});

it('seulement les pages de texte : une autre adresse ne rend rien', async () => {
  const get = (page: string, res: Response) => (GET as any)({ params: { page }, rewrite: async () => res }) as Promise<Response>;
  for (const page of ['profil', 'constructor', '../profil', '']) expect((await get(page, new Response('privé'))).status).toBe(404);
  expect((await get('conditions', new Response('', { status: 500 }))).status).toBe(503);
  expect(await (await get('horaires', new Response(HTML))).json()).toMatchObject({ page: 'horaires', url: '/fr/methode/horaires/', title: 'Politique' });
});

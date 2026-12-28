// Les pages de texte du site (gabarit Legal), lues pour l'app : la page est la seule source, son HTML devient des blocs. Rien n'est recopié.
export interface Span { text: string; href?: string; strong?: true; em?: true; code?: true }
export type Block =
  | { type: 'heading' | 'text'; id?: string; spans: Span[] }
  | { type: 'list'; items: Span[][] }
  | { type: 'table'; caption: string | null; head: string[]; rows: Span[][][] }
  /** Ici, la page montre « Refuser » et « Accepter » la mesure : l'app y met son propre réglage. */
  | { type: 'consent' };

/** Adresse de l'app → page du site. */
export const TEXT_PAGES = { methode: 'methode', horaires: 'methode/horaires', confidentialite: 'confidentialite', conditions: 'conditions', 'mentions-legales': 'mentions-legales' } as const;

const ENTITIES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: '\u00a0' };
const decode = (s: string) => s.replace(/&(?:#x([0-9a-f]+)|#(\d+)|(\w+));/gi, (all, hex, dec, name) => (hex ? String.fromCodePoint(parseInt(hex, 16)) : dec ? String.fromCodePoint(+dec) : ENTITIES[name] ?? all));
const same = (a: Omit<Span, 'text'> | undefined, b: Omit<Span, 'text'>) => !!a && a.href === b.href && a.strong === b.strong && a.em === b.em && a.code === b.code;
const plain = (spans: Span[]) => spans.map((s) => s.text).join('');

/** Espaces repliées comme par un navigateur (l'insécable reste), extrémités et morceaux vides retirés. */
function clean(spans: Span[]): Span[] {
  const out: Span[] = [];
  for (const s of spans) {
    let text = decode(s.text.replace(/[ \t\r\n]+/g, ' '));
    if (!out.length || out.at(-1)!.text.endsWith(' ')) text = text.replace(/^ /, '');
    if (same(out.at(-1), s)) out.at(-1)!.text += text;
    else if (text) out.push({ ...s, text });
  }
  const last = out.at(-1);
  if (last) last.text = last.text.replace(/ $/, '');
  return out.filter((s) => s.text);
}

export async function textPage(page: Response) {
  let title: Span[] = [], updated: Span[] = [], into: Span[] | null = null, muted = 0;
  const blocks: Block[] = [], marks: Omit<Span, 'text'>[] = [];
  const table = () => blocks.at(-1) as Extract<Block, { type: 'table' }>;
  const heads: Span[][] = [], captions: Span[][] = [];
  const open = (spans: Span[], el: Element) => { into = spans; el.onEndTag(() => { into = null; }); return spans; };
  const mark = (el: Element, m: Omit<Span, 'text'>) => { marks.push(m); el.onEndTag(() => { marks.pop(); }); };
  const on = (tag: string, element: (el: Element) => void) => rewriter.on(`article.prose ${tag}`, { element });
  const rewriter = new HTMLRewriter();
  on('h1', (el) => { title = open([], el); });
  for (const tag of ['h2', 'p'] as const) on(tag, (el) => {
    const css = el.getAttribute('class'), id = el.getAttribute('id');
    if (css === 'updated') { updated = open([], el); return; }
    if (css === 'mesure') { blocks.push({ type: 'consent' }); return; }
    blocks.push({ type: tag === 'h2' ? 'heading' : 'text', ...(id && { id }), spans: open([], el) });
  });
  on('ul', () => { blocks.push({ type: 'list', items: [] }); });
  on('li', (el) => { (blocks.at(-1) as Extract<Block, { type: 'list' }>).items.push(open([], el)); });
  on('table', () => { blocks.push({ type: 'table', caption: null, head: [], rows: [] }); });
  on('caption', (el) => { captions.push(open([], el)); });
  on('thead th', (el) => { heads.push(open([], el)); });
  on('tbody tr', () => { table().rows.push([]); });
  for (const cell of ['tbody th', 'tbody td']) on(cell, (el) => { table().rows.at(-1)!.push(open([], el)); });
  on('a', (el) => mark(el, { href: decode(el.getAttribute('href') ?? '') }));
  on('strong', (el) => {
    if (!el.hasAttribute('data-consent-state')) return mark(el, { strong: true });
    // Phrase que la page remplace selon le choix de mesure de l'appareil : elle ne parle que du site.
    muted++; el.onEndTag(() => { muted--; });
  });
  on('em', (el) => mark(el, { em: true }));
  on('code', (el) => mark(el, { code: true }));
  on('br', () => { if (into?.length) into.push({ text: ' ' }); });
  on('span.slot', () => { if (into?.length) into.push({ text: ', ' }); }); // deux créneaux : côte à côte dans la page
  rewriter.on('article.prose', { text: ({ text }) => {
    if (!into || muted || !text) return;
    const m = Object.assign({}, ...marks) as Omit<Span, 'text'>, last = into.at(-1);
    if (same(last, m)) last!.text += text;
    else into.push({ ...m, text });
  } });
  await rewriter.transform(page).arrayBuffer();
  for (const b of blocks) {
    if (b.type === 'heading' || b.type === 'text') b.spans = clean(b.spans);
    else if (b.type === 'list') b.items = b.items.map(clean);
    else if (b.type === 'table') { b.rows = b.rows.map((r) => r.map(clean)); if (heads.length) b.head = heads.splice(0).map((h) => plain(clean(h))); if (captions.length) b.caption = plain(clean(captions.shift()!)); }
  }
  return { title: plain(clean(title)), updated: plain(clean(updated)), blocks };
}

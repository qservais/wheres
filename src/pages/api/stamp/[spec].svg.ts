import type { APIRoute } from 'astro';
import { renderStamp, STAMP_INKS, type StampTemplate } from '../../../lib/stamp-renderer';
import { STAMP_MATRICES } from '../../../lib/visit-stamps';
import templates from '../../../lib/stamp-templates.json';

// GET /api/stamp/<matrice>.<encre 0-2>.<AAAA-MM-JJ | AAAA-MM | x>.<fr|nl|en|es>.svg : cachet du journal.
// Aucune donnée de membre : seulement une forme, une encre et une date ; réponse identique pour tous, donc cache public long.
const SPEC = /^([a-z]+)\.([0-2])\.(\d{4}-\d{2}(?:-\d{2})?|x)\.(fr|nl|en|es)$/;

export const GET: APIRoute = ({ params }) => {
  const m = SPEC.exec(params.spec ?? '');
  if (!m || !STAMP_MATRICES.includes(m[1])) return new Response('Introuvable', { status: 404 });
  const [, templateId, ink, date, locale] = m;
  const svg = renderStamp(templates as StampTemplate[], { templateId, ink: STAMP_INKS[+ink], localDate: date === 'x' ? null : date, locale, instanceId: m[0], rotation: 0 });
  return new Response(svg, {
    headers: {
      'content-type': 'image/svg+xml; charset=utf-8',
      'cache-control': 'public, max-age=31536000, immutable',
      'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; sandbox",
      'x-content-type-options': 'nosniff',
    },
  });
};

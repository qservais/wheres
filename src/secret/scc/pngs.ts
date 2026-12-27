// Images PRIVÉES des stickers secrets pour l'app, qui ne lit pas le SVG (scripts/brand-png.mjs). Chargées à la demande, par /api/me/secrets/<id>.png seulement.
const FILES = import.meta.glob<string>('./png/*.png', { query: '?inline', import: 'default' });

export async function secretPng(id: string): Promise<Uint8Array<ArrayBuffer> | null> {
  const uri = await FILES[`./png/${id}.png`]?.();
  return uri ? Uint8Array.from(atob(uri.slice(uri.indexOf(',') + 1)), (c) => c.charCodeAt(0)) : null;
}

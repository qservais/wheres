// Style « plan papier imprimé » sur les tuiles vectorielles OpenFreeMap (OpenMapTiles), les mêmes que positron.
// Filtres en `match` : jamais de comparaison numérique sur une propriété absente (warning « found null » de positron).
import type { StyleSpecification, ExpressionSpecification, LayerSpecification } from 'maplibre-gl';

const CREME = '#F5EDDA';
const COBALT = '#2044B8';
const EAU = '#9DB8E8';
const MIEL = '#F5C232';
const TOMATE = '#EC4C2F';
const PAPIER = '#FFFDF7';
const FONT = ['Noto Sans Regular'];
const NAME: ExpressionSpecification = ['coalesce', ['get', 'name:fr'], ['get', 'name']];
const isClass = (...c: string[]): ExpressionSpecification => ['match', ['get', 'class'], c, true, false];
const label = { 'text-color': COBALT, 'text-halo-color': CREME, 'text-halo-width': 1.5 };

export function paperStyle(): StyleSpecification {
  return {
    version: 8,
    glyphs: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    sources: { omt: { type: 'vector', url: 'https://tiles.openfreemap.org/planet' } },
    layers: [
      { id: 'papier', type: 'background', paint: { 'background-color': CREME } },
      { id: 'parcs', type: 'fill', source: 'omt', 'source-layer': 'park', paint: { 'fill-color': MIEL, 'fill-opacity': 0.35 } },
      { id: 'verdure', type: 'fill', source: 'omt', 'source-layer': 'landcover', filter: isClass('wood', 'grass'), paint: { 'fill-color': MIEL, 'fill-opacity': 0.35 } },
      { id: 'eau', type: 'fill', source: 'omt', 'source-layer': 'water', paint: { 'fill-color': EAU } },
      { id: 'rivieres', type: 'line', source: 'omt', 'source-layer': 'waterway', paint: { 'line-color': EAU, 'line-width': 1.2 } },
      { id: 'batiments', type: 'fill', source: 'omt', 'source-layer': 'building', minzoom: 14, paint: { 'fill-color': COBALT, 'fill-opacity': 0.06 } },
      { id: 'rails', type: 'line', source: 'omt', 'source-layer': 'transportation', filter: isClass('rail', 'transit'),
        paint: { 'line-color': COBALT, 'line-width': 0.6, 'line-opacity': 0.6, 'line-dasharray': [3, 2] } },
      { id: 'chemins', type: 'line', source: 'omt', 'source-layer': 'transportation', minzoom: 14, filter: isClass('path', 'pedestrian'),
        paint: { 'line-color': COBALT, 'line-width': 0.6, 'line-opacity': 0.45, 'line-dasharray': [2, 2] } },
      { id: 'rues', type: 'line', source: 'omt', 'source-layer': 'transportation', filter: isClass('minor', 'service', 'track'),
        layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': COBALT, 'line-width': 0.6, 'line-opacity': 0.8 } },
      { id: 'axes', type: 'line', source: 'omt', 'source-layer': 'transportation', filter: isClass('secondary', 'tertiary'),
        layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': COBALT, 'line-width': 0.9 } },
      { id: 'grands-axes', type: 'line', source: 'omt', 'source-layer': 'transportation', filter: isClass('motorway', 'trunk', 'primary'),
        layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': COBALT, 'line-width': 1.2 } },
      { id: 'noms-eau', type: 'symbol', source: 'omt', 'source-layer': 'water_name',
        layout: { 'text-field': NAME, 'text-font': FONT, 'text-size': 12 }, paint: label },
      { id: 'noms-rues', type: 'symbol', source: 'omt', 'source-layer': 'transportation_name', minzoom: 14,
        filter: isClass('primary', 'secondary', 'tertiary', 'minor', 'trunk'),
        layout: { 'text-field': NAME, 'text-font': FONT, 'text-size': 11, 'symbol-placement': 'line' }, paint: label },
      { id: 'quartiers', type: 'symbol', source: 'omt', 'source-layer': 'place', filter: isClass('suburb', 'neighbourhood', 'quarter'),
        layout: { 'text-field': NAME, 'text-font': FONT, 'text-size': 12, 'text-transform': 'uppercase', 'text-letter-spacing': 0.12 }, paint: label },
      { id: 'villes', type: 'symbol', source: 'omt', 'source-layer': 'place', filter: isClass('city', 'town', 'village'),
        layout: { 'text-field': NAME, 'text-font': FONT, 'text-size': 15, 'text-transform': 'uppercase', 'text-letter-spacing': 0.15 }, paint: label },
    ],
  };
}

/** Regroupement des cafés : le même calcul sur le site et dans l'app. */
export const CLUSTER = { cluster: true, clusterRadius: 44, clusterMaxZoom: 15 };
const isVisited = ['get', 'visited'] as ['get', string];

/** Tampons : pastille de regroupement cobalt avec le nombre, café à visiter cerclé cobalt, café visité Tomate, café choisi plein. Sources : `cafes` et `sel`. */
export const cafeLayers: LayerSpecification[] = [
  { id: 'clusters', type: 'circle', source: 'cafes', filter: ['has', 'point_count'],
    paint: { 'circle-color': COBALT, 'circle-radius': ['step', ['get', 'point_count'], 17, 5, 21, 15, 25], 'circle-stroke-color': PAPIER, 'circle-stroke-width': 3 } },
  { id: 'cluster-n', type: 'symbol', source: 'cafes', filter: ['has', 'point_count'],
    layout: { 'text-field': ['get', 'point_count_abbreviated'], 'text-font': ['Noto Sans Bold'], 'text-size': 14, 'text-allow-overlap': true },
    paint: { 'text-color': PAPIER } },
  { id: 'points', type: 'circle', source: 'cafes', filter: ['!', ['has', 'point_count']],
    paint: { 'circle-radius': 11, 'circle-color': ['case', isVisited, TOMATE, PAPIER], 'circle-stroke-color': ['case', isVisited, TOMATE, COBALT], 'circle-stroke-width': 2.5 } },
  { id: 'points-ring', type: 'circle', source: 'cafes', filter: ['!', ['has', 'point_count']],
    paint: { 'circle-radius': 6, 'circle-color': 'rgba(0,0,0,0)', 'circle-stroke-color': ['case', isVisited, PAPIER, COBALT], 'circle-stroke-width': 1.5 } },
  { id: 'sel', type: 'circle', source: 'sel',
    paint: { 'circle-radius': 16, 'circle-color': ['case', isVisited, TOMATE, COBALT], 'circle-stroke-color': PAPIER, 'circle-stroke-width': 4 } },
  { id: 'sel-ring', type: 'circle', source: 'sel',
    paint: { 'circle-radius': 7, 'circle-color': 'rgba(0,0,0,0)', 'circle-stroke-color': PAPIER, 'circle-stroke-width': 2 } },
];

/** Le style complet embarqué dans l'app iPhone (`node scripts/map-style.mjs`) : le fond, et les cafés dans deux sources vides que l'app remplit. */
export function appStyle(): StyleSpecification {
  const s = paperStyle(), data = { type: 'FeatureCollection' as const, features: [] };
  // Le nombre d'un regroupement est une image que l'app dessine (« n22 ») : hors ligne, la police du réseau manquerait.
  const layers = cafeLayers.map((l): LayerSpecification => l.id === 'cluster-n' && l.type === 'symbol' ? { id: l.id, type: l.type, source: l.source, filter: l.filter, layout: { 'icon-image': ['concat', 'n', ['get', 'point_count_abbreviated']], 'icon-allow-overlap': true } } : l);
  return { ...s, sources: { ...s.sources, cafes: { type: 'geojson', data, ...CLUSTER }, sel: { type: 'geojson', data } }, layers: [...s.layers, ...layers] };
}

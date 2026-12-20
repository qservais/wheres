// Style « plan papier imprimé » sur les tuiles vectorielles OpenFreeMap (OpenMapTiles), les mêmes que positron.
// Filtres en `match` : jamais de comparaison numérique sur une propriété absente (warning « found null » de positron).
import type { StyleSpecification, ExpressionSpecification } from 'maplibre-gl';

const CREME = '#F5EDDA';
const COBALT = '#2044B8';
const EAU = '#9DB8E8';
const MIEL = '#F5C232';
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

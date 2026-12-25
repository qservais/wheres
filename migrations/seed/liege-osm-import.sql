-- Une base déjà gérée en direct ne se recharge pas depuis ce fichier : cette ligne arrête tout avant la première écriture.
SELECT CASE WHEN EXISTS (SELECT 1 FROM audit_log WHERE entity = 'cafe') THEN json('base deja geree : ne pas rejouer le seed') END;
-- Les 10 cafés repérés sur OpenStreetMap (ODbL) le 21/12/2026, à l'état d'import : sans ces lignes, une base neuve ne retrouve ni Slow Now, ni Le Péristyle, ni Mapa.
-- À passer avant liege-osm-drafts.sql, qui complète les fiches. Ne touche jamais une ligne existante et ne publie rien.
INSERT INTO cafes (id, city_id, slug, name, address, lat, lon, coords_source, status, created_at, updated_at) VALUES
  ('01OSMMXXNA9UB0', '01MA9N5CG0S8K88X0P3H0XT3CX', 'le-cafe-des-arts', 'Le Café des Arts', 'Place du Vingt-Août 18', 50.6406433, 5.5749377, 'osm:node/5562635214', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNA9UB1', '01MA9N5CG0S8K88X0P3H0XT3CX', 'slow-now', 'Slow Now', 'Rue de Fétinne 39', 50.6269982, 5.5820032, 'osm:node/6652529897', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNA9UB2', '01MA9N5CG0S8K88X0P3H0XT3CX', 'merlix-cats-cafe', 'Merlix Cats café', 'Rue des Clarisses 50', 50.6386375, 5.5709351, 'osm:node/10244941153', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNA9UB3', '01MA9N5CG0S8K88X0P3H0XT3CX', 'le-peristyle', 'Le Péristyle', 'Rue Fusch 3', 50.6352369, 5.5621928, 'osm:node/11065195826', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNA9UB4', '01MA9N5CG0S8K88X0P3H0XT3CX', 'cafe-jasette', 'Café Jasette', 'Rue Maghin 75', 50.6508142, 5.5877954, 'osm:node/13786700375', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNA9UB5', '01MA9N5CG0S8K88X0P3H0XT3CX', 'brunch-de-ginette', 'Le Brunch de Ginette', 'Boulevard d''Avroy 90', 50.6364726, 5.5673564, 'osm:node/13834670348', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNA9UB6', '01MA9N5CG0S8K88X0P3H0XT3CX', 'la-rive', 'La Rive', 'Boulevard d''Avroy 70', 50.6373299, 5.5672174, 'osm:node/13834676120', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNA9UB7', '01MA9N5CG0S8K88X0P3H0XT3CX', 'mapa', 'Mapa', 'Rue Saint-Gilles 114', 50.6383792, 5.5638753, 'osm:node/13970084492', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNDXOBB0', '01MA9N5CG0S8K88X0P3H0XT3CX', 'quebec-cafe', 'Le Québec Café', '', 50.6312292, 5.5467808, 'osm:node/1637501045', 'to_verify', 1797854400000, 1797854400000),
  ('01OSMMXXNDXOBB1', '01MA9N5CG0S8K88X0P3H0XT3CX', 'coffee-time', 'Coffee Time', '', 50.6245705, 5.5663525, 'osm:node/5303227753', 'to_verify', 1797854400000, 1797854400000)
ON CONFLICT DO NOTHING;

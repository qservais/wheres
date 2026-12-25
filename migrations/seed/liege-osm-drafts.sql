-- Une base déjà gérée en direct ne se recharge pas depuis ce fichier : cette ligne arrête tout avant la première écriture.
SELECT CASE WHEN EXISTS (SELECT 1 FROM audit_log WHERE entity = 'cafe') THEN json('base deja geree : ne pas rejouer le seed') END;
-- Complément des 10 fiches importées d'OSM (ids 01OSMMXX…, statut to_verify), 21/12/2026.
-- Écrit à la main : ces lignes ne viennent pas de seed-liege.mjs (ids non stableId), d'où ce fichier séparé.
-- Rejouable : UPDATE + DELETE/INSERT des sources et horaires de ces seules fiches. Ne publie rien :
-- la publication passe par scripts/ops/publish-cafe.ts. Sources lues le 21/12/2026 ; rien de Google.
-- 1797854400000 = 2026-12-21T12:00:00Z

DELETE FROM field_sources WHERE cafe_id LIKE '01OSMMXX%';
DELETE FROM opening_hours WHERE cafe_id LIKE '01OSMMXX%';

-- slow-now : ouvert (site et Instagram actifs en décembre 2026).
UPDATE cafes SET name = 'Slow Now', address = 'Rue de Fétinne 39', postal_code = '4020', quartier = 'Longdoz / Médiacité',
  website = 'https://www.slownow.be/',
  specialties = '["thés et infusions","pâtisserie maison","potage et quiche du jour"]', tags = '["patisserie"]',
  editorial_fr = 'Slow Now, rue de Fétinne, est d''abord une boutique « slow living » : thés et infusions, bougies, papeterie, objets d''artisans du coin. Dans la partie café, la carte des boissons change avec les saisons, et il y a selon les jours un cookie, une part de gâteau ou de cake. Chaque jour aussi, un potage ou une part de quiche avec une salade. Tu viens à plusieurs ? Le site conseille de réserver par téléphone.',
  editorial_author = 'La rédaction Where''s Coffee?', verified_at = 1797854400000, updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB1';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB1', 'coords', 'https://www.openstreetmap.org/node/6652529897', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB1', 'fiche', 'https://www.slownow.be/un-cafe-ou-se-poser/', 'site officiel', 1797854400000),
  ('01OSMMXXNA9UB1', 'fiche', 'https://www.slownow.be/a-boire-et-a-savourer/', 'site officiel', 1797854400000),
  ('01OSMMXXNA9UB1', 'fiche', 'https://www.instagram.com/p/DhBFvvfnEFx/', 'instagram officiel', 1797854400000),
  ('01OSMMXXNA9UB1', 'horaires', 'https://www.slownow.be/a-boire-et-a-savourer/', 'horaires officiels', 1797854400000);
INSERT INTO opening_hours (cafe_id, weekday, opens, closes, source, verified_at) VALUES
  ('01OSMMXXNA9UB1', 2, '10:00', '18:00', 'https://www.slownow.be/a-boire-et-a-savourer/', 1797854400000),
  ('01OSMMXXNA9UB1', 3, '10:00', '18:00', 'https://www.slownow.be/a-boire-et-a-savourer/', 1797854400000),
  ('01OSMMXXNA9UB1', 4, '10:00', '18:00', 'https://www.slownow.be/a-boire-et-a-savourer/', 1797854400000),
  ('01OSMMXXNA9UB1', 5, '10:00', '18:00', 'https://www.slownow.be/a-boire-et-a-savourer/', 1797854400000);

-- le-peristyle : café des Serres du Jardin botanique (page officielle à jour).
UPDATE cafes SET address = 'Rue Fusch 3', postal_code = '4000', quartier = 'Saint-Jacques / Avroy',
  website = 'https://www.botaniqueliege.be/fr/le-peristyle', facebook = 'https://www.facebook.com/serres.amis.7/',
  specialties = '["café bio Caféz","pâtisserie","terrasse","Wi-Fi"]', tags = '["patisserie","terrasse"]',
  editorial_fr = 'Le Péristyle, c''est le café des Serres du Jardin botanique, à l''entrée rue Fusch. Tu t''assieds en terrasse ou dans la petite serre intérieure. Le café vient de Caféz : un bio récolté par des coopératives zapatistes. Les pâtisseries sont de Rire&Vivre, les plats du jour des traiteurs Polpé et Tatie Soleil, et la maison annonce zéro boisson de multinationale. Wi-Fi gratuit sur demande ; concerts et expos d''artistes liégeois au fil de l''agenda.',
  editorial_author = 'La rédaction Where''s Coffee?', verified_at = 1797854400000, updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB3';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB3', 'coords', 'https://www.openstreetmap.org/node/11065195826', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB3', 'fiche', 'https://www.botaniqueliege.be/fr/le-peristyle', 'site officiel', 1797854400000),
  ('01OSMMXXNA9UB3', 'horaires', 'https://www.botaniqueliege.be/fr/le-peristyle', 'horaires officiels', 1797854400000);
INSERT INTO opening_hours (cafe_id, weekday, opens, closes, source, verified_at) VALUES
  ('01OSMMXXNA9UB3', 1, '10:00', '18:00', 'https://www.botaniqueliege.be/fr/le-peristyle', 1797854400000),
  ('01OSMMXXNA9UB3', 2, '10:00', '18:00', 'https://www.botaniqueliege.be/fr/le-peristyle', 1797854400000),
  ('01OSMMXXNA9UB3', 3, '10:00', '18:00', 'https://www.botaniqueliege.be/fr/le-peristyle', 1797854400000),
  ('01OSMMXXNA9UB3', 4, '10:00', '18:00', 'https://www.botaniqueliege.be/fr/le-peristyle', 1797854400000),
  ('01OSMMXXNA9UB3', 5, '10:00', '18:00', 'https://www.botaniqueliege.be/fr/le-peristyle', 1797854400000);

-- mapa : ouvert, horaires officiels ; aucun tag de filtre sourçable → reste to_verify.
UPDATE cafes SET name = 'Mapa', address = 'Rue Saint-Gilles 114', postal_code = '4000', quartier = 'Saint-Jacques / Avroy',
  website = 'https://chezmapa.be/', specialties = '["petit-déjeuner","lunch fait maison","café Meers"]', tags = '[]',
  editorial_fr = 'Mapa veut dire « pains » en lingala. Christiane y cuisine des lunchs faits maison : sandwichs sur le pain de l''Arche du Pain, soupes, salades. Le matin, croissants et cookies avec un café des Cafés Meers. Ouvert en semaine seulement, sur place ou à emporter.',
  editorial_author = 'La rédaction Where''s Coffee?', updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB7';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB7', 'coords', 'https://www.openstreetmap.org/node/13970084492', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB7', 'fiche', 'https://chezmapa.be/', 'site officiel', 1797854400000),
  ('01OSMMXXNA9UB7', 'horaires', 'https://chezmapa.be/', 'horaires officiels', 1797854400000);
INSERT INTO opening_hours (cafe_id, weekday, opens, closes, source, verified_at) VALUES
  ('01OSMMXXNA9UB7', 0, '08:00', '17:00', 'https://chezmapa.be/', 1797854400000),
  ('01OSMMXXNA9UB7', 1, '08:00', '17:00', 'https://chezmapa.be/', 1797854400000),
  ('01OSMMXXNA9UB7', 2, '08:00', '17:00', 'https://chezmapa.be/', 1797854400000),
  ('01OSMMXXNA9UB7', 3, '08:00', '17:00', 'https://chezmapa.be/', 1797854400000),
  ('01OSMMXXNA9UB7', 4, '08:00', '17:00', 'https://chezmapa.be/', 1797854400000);

-- le-cafe-des-arts : ouvert, mais horaires contradictoires (Instagram Lu-Sa 10-19, site 11-23, JSON-LD du site Ma-Sa 10-18:30) → to_verify.
UPDATE cafes SET name = 'Le Café des Arts', address = 'Place du Vingt-Août 18', postal_code = '4000', quartier = 'Centre',
  website = 'https://www.le-cafe-des-arts.be/', instagram = 'https://www.instagram.com/le.cafedesarts/', updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB0';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB0', 'coords', 'https://www.openstreetmap.org/node/5562635214', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB0', 'fiche', 'https://www.le-cafe-des-arts.be/', 'site officiel', 1797854400000),
  ('01OSMMXXNA9UB0', 'fiche', 'https://www.instagram.com/le.cafedesarts/', 'instagram officiel', 1797854400000);

-- merlix-cats-cafe : ouvert (posts décembre 2026), site merlix.cafe hors ligne, horaires de fin d'année modifiés et non publiés en texte → to_verify.
UPDATE cafes SET address = 'Rue des Clarisses 50', postal_code = '4000', quartier = 'Saint-Paul / Cathédrale', website = NULL,
  instagram = 'https://www.instagram.com/merlixcatscafe/', facebook = 'https://www.facebook.com/MerlixCatsCafe/', updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB2';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB2', 'coords', 'https://www.openstreetmap.org/node/10244941153', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB2', 'fiche', 'https://www.instagram.com/merlixcatscafe/', 'instagram officiel', 1797854400000);

-- cafe-jasette : ouvert (n'est plus en travaux, posts décembre 2026), aucun horaire régulier publié ; quartier Saint-Léonard hors liste → to_verify.
UPDATE cafes SET address = 'Rue Maghin 75', postal_code = '4000',
  instagram = 'https://www.instagram.com/cafe.jasette/', facebook = 'https://www.facebook.com/61577765760553', updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB4';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB4', 'coords', 'https://www.openstreetmap.org/node/13786700375', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB4', 'fiche', 'https://www.instagram.com/cafe.jasette/', 'instagram officiel', 1797854400000);

-- la-rive : brunch / sandwicherie / café, adresse d'après le compte TikTok officiel ; pas d'horaires → to_verify.
UPDATE cafes SET name = 'La Rive', address = 'Boulevard d''Avroy 70', postal_code = '4000', quartier = 'Saint-Jacques / Avroy', updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB6';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB6', 'coords', 'https://www.openstreetmap.org/node/13834676120', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB6', 'fiche', 'https://www.tiktok.com/@la.rive_brunch', 'tiktok officiel', 1797854400000);

-- quebec-cafe : ouvert Ve-Di 9-14 (bio Instagram), mais adresse seulement sur des annuaires → to_verify.
UPDATE cafes SET name = 'Le Québec Café', instagram = 'https://www.instagram.com/le_quebec_cafe/',
  facebook = 'https://www.facebook.com/p/Le-Qu%C3%A9bec-Caf%C3%A9-100039830476234/', updated_at = 1797854400000
WHERE id = '01OSMMXXNDXOBB0';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNDXOBB0', 'coords', 'https://www.openstreetmap.org/node/1637501045', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNDXOBB0', 'fiche', 'https://www.instagram.com/le_quebec_cafe/', 'instagram officiel', 1797854400000);

-- brunch-de-ginette : « FERMÉ DÉFINITIVEMENT » (bio Instagram, post d'adieu du 08/12/2026).
UPDATE cafes SET name = 'Le Brunch de Ginette', address = 'Boulevard d''Avroy 90', postal_code = '4000', quartier = 'Saint-Jacques / Avroy',
  instagram = 'https://www.instagram.com/lebrunchdeginette/', status = 'closed', updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB5';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB5', 'coords', 'https://www.openstreetmap.org/node/13834670348', 'openstreetmap (ODbL)', 1797854400000),
  ('01OSMMXXNA9UB5', 'fiche', 'https://www.instagram.com/p/DgsyDy2kYdc/', 'instagram officiel', 1797854400000);

-- coffee-time : comptoir niveau 0 de la gare des Guillemins d'après OSM, aucune source officielle → inchangé, to_verify.

-- mapa, complément du 21/12/2026 : carte officielle + photo de devanture transmises par Quentin.
-- Carte = data/liege/menus.json["mapa"] ; photo = data/liege/photos/mapa-1.webp, envoyée à la main sur R2
-- (npx wrangler r2 object put wheres-coffee-media/cafes/01OSMMXXNA9UB7/1.webp --local|--remote --file …).
UPDATE cafes SET specialties = '["petit-déjeuner","pains perdus","lunch fait maison","café Meers","matcha latte","à emporter","terrasse"]',
  tags = '["matcha","terrasse"]', phone = '+32 470 40 56 22', menu = '{"source_url": "https://chezmapa.be/", "source_type": "carte officielle (photo transmise par Quentin)", "retrieved_at": "2026-12-21", "sections": [{"name": "Petits-déjeuners", "items": [{"name": "Croissant / pain au chocolat", "price": 1.8, "note": null}, {"name": "Pain perdu nature", "price": 10, "note": "garni de fruits de saison"}, {"name": "Pain perdu au sirop d''agave", "price": 10, "note": "garni de fruits de saison"}, {"name": "Pain perdu au beurre de cacahuète", "price": 10, "note": "garni de fruits de saison"}, {"name": "Petit-déjeuner sucré", "price": 10, "note": "croissant ou pain au chocolat, jus Jusré, boisson chaude"}, {"name": "Petit-déjeuner salé", "price": 10, "note": "œuf, jambon, salade, pain, boisson chaude"}]}, {"name": "Sandwichs", "items": [{"name": "Le « Creamy Chicken »", "price": 8.5, "note": "poulet, sauce tahini, oignons rouges, persil, cornichons, romaine"}, {"name": "Le Mapa", "price": 8.5, "note": "boulettes maison, sauce tartare maison, œufs durs, oignons rouges, roquette"}, {"name": "Le HEC", "price": 8.5, "note": "polpette maison, sauce tomate, pignons, parmesan, aubergine, roquette"}, {"name": "Club sandwich", "price": 8.5, "note": "comté, jambon cuit, mayonnaise, tomates, œuf, cornichons, salade"}, {"name": "Le Saint-Gilles", "price": 8.5, "note": "thon mayo, oignons rouges, citron vert, anchois, persil"}, {"name": "Le sandwich du Sud", "price": 8.5, "note": "poulet sauté, bananes plantains, tomates, oignons rouges, poivrons"}, {"name": "Menu étudiant", "price": 8, "note": "un sandwich avec un soft ou une eau"}]}, {"name": "Salades, soupe, desserts", "items": [{"name": "Salade du jour", "price": 10, "note": "deux salades maison au choix"}, {"name": "Soupe du jour", "price": 4, "note": null}, {"name": "Classic cookie", "price": 2.5, "note": null}, {"name": "Special cookie", "price": 2.8, "note": null}]}, {"name": "Cafés", "items": [{"name": "Espresso", "price": 2.8, "note": null}, {"name": "Espresso macchiato", "price": 3.5, "note": null}, {"name": "Café", "price": 3.5, "note": null}, {"name": "Lungo", "price": 3.9, "note": null}, {"name": "Déca", "price": 3.5, "note": null}, {"name": "Cappuccino", "price": 3.5, "note": null}, {"name": "Latte macchiato", "price": 4.5, "note": null}, {"name": "Hot chocolate", "price": 4.5, "note": null}, {"name": "Matcha latte", "price": 6.5, "note": null}, {"name": "Matcha latte vanille", "price": 6.5, "note": null}, {"name": "Supplément lait végétal, déca, crème, sirop ou extra shot", "price": 0.5, "note": null}]}, {"name": "Boissons froides", "items": [{"name": "Freddo espresso", "price": 3.5, "note": "double espresso glacé"}, {"name": "Iced americano", "price": 3.5, "note": null}, {"name": "Iced cappuccino", "price": 4, "note": null}, {"name": "Iced chai", "price": 5, "note": null}, {"name": "Iced latte", "price": 4.5, "note": "arôme vanille ou caramel +0,5 €"}, {"name": "Iced matcha latte", "price": 6.5, "note": null}, {"name": "Limonade maison", "price": 3.5, "note": "gingembre et citron"}, {"name": "Jus Jusré", "price": 3.5, "note": "orange ; carottes-pomme-orange-curcuma 3,55 €"}, {"name": "Kombucha", "price": 3.5, "note": "pêche, églantier, hibiscus"}]}, {"name": "Thé, softs, bières, vin", "items": [{"name": "Thé Dammann", "price": 4.5, "note": null}, {"name": "Softs", "price": 2.5, "note": "Spa, Pepsi ; Paola 3,5 € ; Ice Tea Green 3 €"}, {"name": "Jupiler", "price": 2.5, "note": null}, {"name": "Smash Original", "price": 5.2, "note": null}, {"name": "Curtius", "price": 5.5, "note": null}, {"name": "Verre de vin du patron", "price": 4, "note": null}]}]}',
  editorial_fr = 'Mapa veut dire « pains » en lingala. Christiane y cuisine des lunchs faits maison : sandwichs sur le pain de l''Arche de Pain, deux salades du jour, une soupe. Le matin, pains perdus aux fruits de saison ou croissant, avec un café des Cafés Meers ; il y a aussi un matcha latte, chaud ou glacé. Quelques tables jaunes sur le trottoir, et tout se prend aussi à emporter. Ouvert en semaine, dès 7h30.', verified_at = 1797854400000, updated_at = 1797854400000
WHERE id = '01OSMMXXNA9UB7';
DELETE FROM opening_hours WHERE cafe_id = '01OSMMXXNA9UB7';
DELETE FROM field_sources WHERE cafe_id = '01OSMMXXNA9UB7' AND field = 'horaires';
INSERT INTO field_sources (cafe_id, field, source_url, source_type, verified_at) VALUES
  ('01OSMMXXNA9UB7', 'horaires', 'https://chezmapa.be/', 'carte officielle (photo transmise par Quentin)', 1797854400000),
  ('01OSMMXXNA9UB7', 'fiche', 'https://chezmapa.be/#carte-officielle', 'carte officielle (photo transmise par Quentin)', 1797854400000);
INSERT INTO opening_hours (cafe_id, weekday, opens, closes, source, verified_at) VALUES
  ('01OSMMXXNA9UB7', 0, '07:30', '17:00', 'carte officielle (photo transmise par Quentin)', 1797854400000),
  ('01OSMMXXNA9UB7', 1, '07:30', '17:00', 'carte officielle (photo transmise par Quentin)', 1797854400000),
  ('01OSMMXXNA9UB7', 2, '07:30', '17:00', 'carte officielle (photo transmise par Quentin)', 1797854400000),
  ('01OSMMXXNA9UB7', 3, '07:30', '17:00', 'carte officielle (photo transmise par Quentin)', 1797854400000),
  ('01OSMMXXNA9UB7', 4, '07:30', '17:00', 'carte officielle (photo transmise par Quentin)', 1797854400000);
INSERT INTO cafe_media (id, cafe_id, r2_key, source_url, author, platform, retrieved_at, alt_fr, status, position) VALUES
  ('01OSMMXXNA9UB7M1', '01OSMMXXNA9UB7', 'cafes/01OSMMXXNA9UB7/1.webp', 'https://chezmapa.be/', 'Quentin', 'photo transmise par Quentin', 1797854400000, 'Devanture de Mapa, rue Saint-Gilles, avec une table et des chaises jaunes sur le trottoir', 'active', 1)
  ON CONFLICT(id) DO UPDATE SET position = excluded.position;

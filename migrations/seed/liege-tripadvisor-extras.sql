-- Une base déjà gérée en direct ne se recharge pas depuis ce fichier : cette ligne arrête tout avant la première écriture.
SELECT CASE WHEN EXISTS (SELECT 1 FROM audit_log WHERE entity = 'cafe') THEN json('base deja geree : ne pas rejouer le seed') END;
-- Compléments issus de l'audit TripAdvisor du 21/12/2026 (fiches « verified » seulement).
-- Uniquement des faits absents de nos fiches : téléphone, tags. Aucune note, aucun avis, aucun horaire repris.
UPDATE cafes SET phone='+32 495 18 47 29' WHERE slug='8grams-store' AND phone IS NULL;
UPDATE cafes SET phone='+32 499 61 04 31' WHERE slug='darius-cafe' AND phone IS NULL;
UPDATE cafes SET phone='+32 471 90 82 63' WHERE slug='get-your-mug-carmes' AND phone IS NULL;
UPDATE cafes SET phone='+32 484 47 79 93' WHERE slug='grand-maison' AND phone IS NULL;
UPDATE cafes SET phone='+32 4 343 56 85' WHERE slug='la-cafeiere' AND phone IS NULL;
UPDATE cafes SET phone='+32 4 343 06 04' WHERE slug='madame-boverie' AND phone IS NULL;
UPDATE cafes SET phone='+32 4 344 44 12' WHERE slug='slow-now' AND phone IS NULL;
UPDATE cafes SET tags=json_insert(tags,'$[#]','terrasse') WHERE slug IN ('8grams-store','the-coffee-liege-yosh-club','madame-boverie') AND NOT EXISTS (SELECT 1 FROM json_each(cafes.tags) WHERE value='terrasse');
UPDATE cafes SET tags=json_insert(tags,'$[#]','brunch') WHERE slug='grand-maison' AND NOT EXISTS (SELECT 1 FROM json_each(cafes.tags) WHERE value='brunch');

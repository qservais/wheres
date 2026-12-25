// Copie le guide de production dans la base locale, pour essayer une opération sur les vraies fiches. Lit la production, n'écrit que la base locale.
// La liste des tables et des colonnes est fermée : ni membre, ni gérant, ni offre, ni auteur ou note d'une date. Les fichiers des photos ne suivent pas.
import { COPIE, copier } from './_copie';
import { connect } from './_cli';

const [prod, local] = [await connect('prod', { lecture: true }), await connect('dev')];
try {
  console.log(JSON.stringify(await copier(prod.env.DB, local.env.DB), null, 2));
  console.log(`Tables copiées : ${Object.keys(COPIE).join(', ')}`);
} finally { await Promise.all([prod.dispose(), local.dispose()]); }

// Affiche les candidats Google pour un café, sans rien écrire en base (hors compteur api_usage, plafond 200/j).
import { run, required } from './_cli';
import { matchPlace } from './ops';
import { GooglePlaceProvider } from '../../src/providers/place-provider';

run('match-place --env dev|prod --cafe <id|slug>   puis wc.ts cafe google avec le placeId retenu', { cafe: { type: 'string' } }, 'courante',
  async ({ db, env, args }) => {
    if (!env.GOOGLE_PLACES_SERVER_KEY) throw new Error('GOOGLE_PLACES_SERVER_KEY absente (.dev.vars)');
    const { cafe, candidates } = await matchPlace(db, new GooglePlaceProvider(env, db), required(args.cafe, 'cafe'));
    return { cafe: { id: cafe.id, name: cafe.name, address: cafe.address }, candidates };
  });

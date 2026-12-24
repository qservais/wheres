import { run, required } from './_cli';
import { mediaState, removeMedia } from './ops';

run('remove-media --env dev|prod --media <cafe_media.id>', { media: { type: 'string' } }, 'confirmer',
  async ({ db, env, args }) => { await removeMedia(db, env.MEDIA, required(args.media, 'media')); return { removed: args.media }; },
  ({ db, args }) => mediaState(db, required(args.media, 'media')));

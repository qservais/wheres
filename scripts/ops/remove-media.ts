import { run, required } from './_cli';
import { removeMedia } from './ops';

run('remove-media --env dev|prod --media <cafe_media.id>', { media: { type: 'string' } },
  async ({ db, env, args }) => { await removeMedia(db, env.MEDIA, required(args.media, 'media')); return { removed: args.media }; });

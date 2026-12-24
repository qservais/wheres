import { behaviours } from './behaviours';
import { run } from './_cli';

run('member-report --env dev|prod\n  Habitudes des membres, anonymes et en lecture seule. Groupes de moins de cinq membres masqués.', {}, 'lecture', ({ db }) => behaviours(db));

import { run } from './_cli';
import { listReports } from '../../src/domain/reviews';

run('list-reports --env dev|prod   (avis masqués après signalement, avec les signalements)', {}, ({ db }) => listReports(db));

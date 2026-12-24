import { run } from './_cli';
import { listReports } from '../../src/domain/reviews';

run('list-reports --env dev|prod   (avis masqués par un membre, et avis encore publiés signalés sans compte, avec les signalements)', {}, ({ db }) => listReports(db), () => true);

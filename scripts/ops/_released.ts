// Une écriture en production part d'un dossier identique à origin/main : ni retard, ni commit non fusionné, ni fichier modifié.
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { OpsError } from '../../src/domain/cafe-ops';
import { notReleased } from '../../src/domain/ops/limits';

export function assertReleased(root = path.resolve(import.meta.dirname, '../..')): void {
  const git = (...a: string[]) => execFileSync('git', a, { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trimEnd();
  try { git('fetch', '-q', 'origin', 'main'); } catch { throw new OpsError('GitHub ne répond pas : impossible de vérifier que ce dossier est à jour. Rien n’a été écrit.'); }
  const [ahead, behind] = git('rev-list', '--left-right', '--count', 'HEAD...FETCH_HEAD').split('\t').map(Number);
  // Un fichier nouveau compte aussi, là où le code est chargé : il pourrait remplacer un module.
  const listed = [...git('status', '--porcelain', '--untracked-files=no').split('\n'), ...git('status', '--porcelain', '--untracked-files=all', '--', 'src', 'scripts', 'migrations', 'public').split('\n')];
  const modified = [...new Set(listed.filter(Boolean).map((l) => l.slice(3)))], why = notReleased({ ahead, behind, modified });
  if (!why) return;
  if (!modified.length && !ahead && git('branch', '--show-current') === 'main') {
    git('merge', '-q', '--ff-only', 'FETCH_HEAD');
    throw new OpsError('Le dossier était en retard : il vient d’être mis à jour. Rien n’a été écrit, relance la commande.');
  }
  throw new OpsError(`${why} Rien n’a été écrit.`);
}

// Lancé seul, avant une migration ou un déploiement (package.json).
if (process.argv[1] === import.meta.filename) try { assertReleased(); } catch (e) { if (!(e instanceof OpsError)) throw e; console.error(`✗ ${e.message}`); process.exit(1); }

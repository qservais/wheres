// Pastilles « Qu'as-tu pris ? » (DrinkPick.astro) : envoi sur place, sans recharger. Écoute au niveau du document :
// le ticket de tampon arrive dans la page après coup. En capture : avant le routeur, qui enverrait le formulaire lui-même. Sans ce script, chaque pastille reste un bouton d'envoi classique.
document.addEventListener('submit', async (e) => {
  const form = (e.target as HTMLElement).closest<HTMLFormElement>('form[data-drink]');
  const btn = (e as SubmitEvent).submitter;
  if (!form || !btn) return;
  e.preventDefault();
  const status = form.querySelector<HTMLElement>('[data-drink-status]')!;
  const res = await fetch(form.action, { method: 'POST', body: new FormData(form, btn), headers: { accept: 'application/json' } }).catch(() => null);
  // Rien n'a changé côté serveur : les pastilles gardent leur état, on le dit.
  if (!res?.ok) { status.textContent = 'Pas enregistré. Réessaie.'; return; }
  const { drink } = (await res.json()) as { drink: string | null };
  let label = '';
  for (const b of form.querySelectorAll<HTMLButtonElement>('button[name=drink]')) {
    const on = b.dataset.id === drink;
    b.setAttribute('aria-pressed', String(on));
    b.value = on ? '' : b.dataset.id!; // la pastille choisie efface quand on la retouche
    if (on) label = b.textContent ?? '';
  }
  status.textContent = drink ? 'Noté. Touche à nouveau pour effacer.' : 'Effacé.';
  // Journal : la ligne du passage, derrière la feuille, suit.
  const line = document.getElementById(`v-${form.action.split('/').at(-3)}`);
  if (line) { line.dataset.drink = drink ?? ''; line.querySelector('[data-drink-label]')!.textContent = label || 'Ajouter une boisson'; }
}, true);

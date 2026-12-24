// Remet une heure tapée au format de la page en quittant le champ (TimeField.astro), et signale ce qui n'en est pas une.
import { timeText, toTime } from '../lib/saisie';

document.addEventListener('focusout', (e) => {
  const i = (e.target as Element).closest?.<HTMLInputElement>('input[data-time]');
  if (!i) return;
  const t = toTime(i.value), ok = !i.value.trim() || /^\d\d:\d\d$/.test(t);
  if (ok) i.value = i.value.trim() && timeText(t, i.dataset.time);
  i.setCustomValidity(ok ? '' : i.placeholder);
});
document.addEventListener('input', (e) => (e.target as Element).closest?.<HTMLInputElement>('input[data-time]')?.setCustomValidity(''));

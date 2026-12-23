import { env } from 'cloudflare:workers';

export const MAIL_FROM = { name: "Where's Coffee?", email: 'noreply@wheres.coffee' };

export interface Mail { to: string; subject: string; html: string; text?: string; headers?: Record<string, string> }

/**
 * Envoi via le binding Cloudflare Email Sending (`send_email` → `EMAIL`).
 * En dev, le contenu est écrit en console au lieu d'être envoyé. Hors dev, un binding manquant est une erreur :
 * un lien ou un code de connexion ne doit jamais finir dans les journaux du Worker.
 */
export async function sendMail({ to, subject, html, text, headers }: Mail): Promise<void> {
  if (import.meta.env.DEV) {
    console.info(`[mail:dev] à ${to} — ${subject}\n${text ?? html}`);
    return;
  }
  const binding = (env as { EMAIL?: SendEmail }).EMAIL;
  if (!binding) throw new Error('binding EMAIL manquant');
  await binding.send({ from: MAIL_FROM, to, subject, html, text, ...(headers && { headers }) });
}

const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

const CREMA = '#F5EDDA';
const COBALT = '#2044B8';
const TOMATE = '#EC4C2F';
const MIEL = '#F5C232';
// Titres : Bowlby One si le client la connaît, sinon des capitales épaisses système (rien n'est chargé).
const DISPLAY = "'Bowlby One','Arial Black',Impact,Haettenschweiler,sans-serif";
const UI = "Inter,-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif";

const NOT_YOU = "Ce n'est pas toi qui l'as demandé&nbsp;? Ignore cet e-mail, il ne se passera rien.";

/** Gabarit aux couleurs du kit : tableaux et styles en ligne pour les clients mail, logo en PNG hébergé, pas de SVG. */
const layout = (title: string, preheader: string, body: string, footer = NOT_YOU) => `<!doctype html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light only"><title>${title}</title></head>
<body style="margin:0;padding:0;background:${CREMA}">
<div style="display:none;max-height:0;overflow:hidden">${preheader}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="${CREMA}" style="background:${CREMA}">
<tr><td align="center" style="padding:32px 16px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:480px;border:1px solid ${COBALT};background:${CREMA}">
<tr><td style="padding:24px 28px;border-bottom:1px solid ${COBALT}">
<a href="https://wheres.coffee/fr/"><img src="https://wheres.coffee/brand/logo-email.png" width="240" height="40" alt="Where's Coffee?" style="display:block;border:0;width:240px;height:40px;color:${COBALT};font:900 20px ${DISPLAY}"></a>
</td></tr>
<tr><td style="padding:32px 28px 8px;font-family:${UI};color:${COBALT}">
<h1 style="margin:0 0 16px;font-family:${DISPLAY};font-weight:900;font-size:32px;line-height:1.05;text-transform:uppercase;color:${COBALT}">${title}</h1>
${body}
</td></tr>
<tr><td style="padding:24px 28px 28px">
<p style="margin:0;padding-top:16px;border-top:1px solid ${COBALT};font-family:${UI};font-size:13px;line-height:1.5;color:${COBALT}">${footer}</p>
</td></tr>
</table>
</td></tr>
</table>
</body></html>`;

export function magicLinkMail(url: string, ttlMinutes: number): Omit<Mail, 'to'> {
  const u = esc(url);
  return {
    subject: "Ton lien pour entrer · Where's Coffee?",
    text: `Where's Coffee?

TON LIEN POUR ENTRER

Il marche ${ttlMinutes} minutes, une seule fois. Après, il refroidit :
${url}

Ce n'est pas toi qui l'as demandé ? Ignore cet e-mail, il ne se passera rien.
`,
    html: layout('Ton lien pour entrer', `Il marche ${ttlMinutes} minutes, une seule fois.`, `<p style="margin:0 0 28px;font-size:17px;line-height:1.5;color:${COBALT}">Il marche ${ttlMinutes}&nbsp;minutes, une seule fois. Après, il refroidit.</p>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
<td align="center" bgcolor="${TOMATE}" style="background:${TOMATE};border:1px solid ${COBALT}">
<a href="${u}" style="display:block;padding:18px 24px;font-family:${UI};font-size:20px;font-weight:700;line-height:1.2;color:${CREMA};text-decoration:none">Me connecter</a>
</td></tr></table>
<p style="margin:24px 0 0;font-size:13px;line-height:1.5;color:${COBALT}">Le bouton fait la tête&nbsp;? Copie ce lien dans ton navigateur&nbsp;:<br><a href="${u}" style="color:${COBALT};word-break:break-all">${u}</a></p>`),
  };
}

/** Code de connexion de l'app (la webview ne reçoit pas le lien magique). Le code est dans le sujet : lisible depuis la notification. */
export function otpMail(code: string, ttlMinutes: number): Omit<Mail, 'to'> {
  return {
    subject: `Ton code Where's Coffee? : ${code}`,
    text: `Where's Coffee?

TON CODE POUR ENTRER

${code}

Tape-le dans l'app. Il marche ${ttlMinutes} minutes, une seule fois. Après, il refroidit.

Ce n'est pas toi qui l'as demandé ? Ignore cet e-mail, il ne se passera rien.
`,
    html: layout('Ton code pour entrer', `${code} : il marche ${ttlMinutes} minutes, une seule fois.`, `<p style="margin:0 0 28px;font-size:17px;line-height:1.5;color:${COBALT}">Tape-le dans l'app. Il marche ${ttlMinutes}&nbsp;minutes, une seule fois. Après, il refroidit.</p>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
<td align="center" style="padding:18px 24px;border:1px solid ${COBALT};font-family:${DISPLAY};font-weight:900;font-size:40px;line-height:1.2;letter-spacing:8px;color:${COBALT}">${code}</td>
</tr></table>`),
  };
}

/** Récap du mois : uniquement des chiffres réels, calculés par src/domain/recap.ts. Un sticker secret n'y est jamais nommé. */
export interface Recap {
  month: string; // « novembre »
  cafes: number; // cafés différents visités sur le mois (0 : mail « ton passeport t'attend »)
  confirmed: number; // dont tamponnés sur place
  stickers: string[]; // stickers publics gagnés sur le mois
  secrets: number; // stickers secrets gagnés sur le mois : un nombre, pas de nom
  reach?: { name: string; left: number; href: string };
  fresh: { name: string; city: string; href: string }[]; // cafés « Nouveau ! » du guide
  passportUrl: string;
  unsubscribeUrl: string;
}

const n = (count: number, one: string, many: string) => `${count} ${count > 1 ? many : one}`;

export function recapMail(r: Recap): Omit<Mail, 'to'> {
  const idle = r.cafes === 0;
  const title = idle ? "Ton passeport t'attend" : `${r.month[0].toUpperCase()}${r.month.slice(1)} en cafés`;
  const won = r.stickers.length + r.secrets;
  const lines = idle ? [`Aucun café dans ton passeport en ${r.month}. Ta prochaine page est prête.`] : [
    `${n(r.cafes, 'café visité', 'cafés visités')}${r.confirmed ? `, dont ${n(r.confirmed, 'tamponné', 'tamponnés')} sur place` : ''}.`,
    ...(won ? [`${n(won, 'sticker gagné', 'stickers gagnés')} : ${[...r.stickers, ...(r.secrets ? [n(r.secrets, 'sticker secret', 'stickers secrets')] : [])].join(', ')}.`] : []),
  ];
  const reach = r.reach && `${r.reach.left === 1 ? "Plus qu'un pas" : `Encore ${r.reach.left}`} pour ${r.reach.name}.`;
  const outro = idle ? "C'est le seul rappel : tant que ton passeport ne bouge pas, on ne t'écrit plus." : '';
  const cta = r.reach ? { label: 'Voir les cafés qui comptent', href: r.reach.href } : { label: 'Ouvrir mon passeport', href: r.passportUrl };
  const p = (html: string, size = 17) => `<p style="margin:0 0 16px;font-size:${size}px;line-height:1.5;color:${COBALT}">${html}</p>`;
  return {
    subject: `${title} · Where's Coffee?`,
    // Désinscription en un clic côté messagerie (RFC 8058) : POST sur la même adresse, traité dans src/worker.ts.
    headers: { 'List-Unsubscribe': `<${r.unsubscribeUrl}>`, 'List-Unsubscribe-Post': 'List-Unsubscribe=One-Click' },
    text: `Where's Coffee?

${title.toUpperCase()}

${[...lines, reach, outro].filter(Boolean).join('\n')}
${cta.label} : ${cta.href}
${r.fresh.length ? `\nNouveau dans le guide :\n${r.fresh.map((c) => `- ${c.name}, ${c.city} : ${c.href}`).join('\n')}\n` : ''}
Tu reçois ce mail parce que tu as activé le récap du mois dans tes paramètres.
Me désinscrire : ${r.unsubscribeUrl}
`,
    html: layout(esc(title), esc(lines[0]), `${lines.map((l) => p(esc(l))).join('\n')}
${reach ? `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 16px"><tr>
<td bgcolor="${MIEL}" style="background:${MIEL};border:1px solid ${COBALT};padding:14px 16px;font-family:${UI};font-size:17px;font-weight:700;line-height:1.4;color:${COBALT}">${esc(reach)}</td>
</tr></table>` : ''}${outro ? p(esc(outro), 15) : ''}
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:12px 0 0"><tr>
<td align="center" bgcolor="${TOMATE}" style="background:${TOMATE};border:1px solid ${COBALT}">
<a href="${esc(cta.href)}" style="display:block;padding:18px 24px;font-family:${UI};font-size:20px;font-weight:700;line-height:1.2;color:${CREMA};text-decoration:none">${cta.label}</a>
</td></tr></table>
${r.fresh.length ? `<p style="margin:28px 0 8px;font-size:13px;font-weight:700;letter-spacing:1px;text-transform:uppercase;color:${COBALT}">Nouveau dans le guide</p>
${r.fresh.map((c) => `<p style="margin:0 0 8px;font-size:17px;line-height:1.4;color:${COBALT}"><a href="${esc(c.href)}" style="color:${COBALT};font-weight:700">${esc(c.name)}</a>, ${esc(c.city)}</p>`).join('\n')}` : ''}`,
    `Tu reçois ce mail parce que tu as activé le récap du mois dans tes paramètres. <a href="${esc(r.unsubscribeUrl)}" style="color:${COBALT};font-weight:700">Me désinscrire</a>`),
  };
}

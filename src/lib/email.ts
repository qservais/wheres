import { env } from 'cloudflare:workers';

export const MAIL_FROM = { name: "Where's Coffee?", email: 'noreply@wheres.coffee' };

export interface Mail { to: string; subject: string; html: string; text?: string }

/**
 * Envoi via le binding Cloudflare Email Sending (`send_email` → `EMAIL`).
 * En dev (ou sans binding), le contenu est écrit en console au lieu d'être envoyé.
 */
export async function sendMail({ to, subject, html, text }: Mail): Promise<void> {
  const binding = (env as { EMAIL?: SendEmail }).EMAIL;
  if (import.meta.env.DEV || !binding) {
    console.info(`[mail:dev] à ${to} — ${subject}\n${text ?? html}`);
    return;
  }
  await binding.send({ from: MAIL_FROM, to, subject, html, text });
}

const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

const CREMA = '#F5EDDA';
const COBALT = '#2044B8';
const TOMATE = '#EC4C2F';
// Titres : Bowlby One si le client la connaît, sinon des capitales épaisses système (rien n'est chargé).
const DISPLAY = "'Bowlby One','Arial Black',Impact,Haettenschweiler,sans-serif";
const UI = "Inter,-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif";

/** Gabarit aux couleurs du kit : tableaux et styles en ligne pour les clients mail, logo en PNG hébergé, pas de SVG. */
const layout = (title: string, preheader: string, body: string) => `<!doctype html>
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
<p style="margin:0;padding-top:16px;border-top:1px solid ${COBALT};font-family:${UI};font-size:13px;line-height:1.5;color:${COBALT}">Ce n'est pas toi qui l'as demandé&nbsp;? Ignore cet e-mail, il ne se passera rien.</p>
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

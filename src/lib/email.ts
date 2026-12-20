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

export function magicLinkMail(url: string): Omit<Mail, 'to'> {
  return {
    subject: "Votre lien de connexion · Where's Coffee?",
    text: `Bonjour,\n\nPour vous connecter à Where's Coffee?, ouvrez ce lien (valable 15 minutes, une seule fois) :\n${url}\n\nSi vous n'avez rien demandé, ignorez cet e-mail.`,
    html: `<div style="font-family:system-ui,sans-serif;max-width:32rem;margin:auto;color:#1B1714">
<p style="font:900 22px system-ui,sans-serif;color:#1E4A37;text-transform:uppercase">Where's Coffee?</p>
<p>Bonjour,</p><p>Pour vous connecter, touchez le bouton ci-dessous. Le lien est valable 15&nbsp;minutes et ne sert qu'une fois.</p>
<p><a href="${esc(url)}" style="display:inline-block;background:#1E4A37;color:#F5EDDA;padding:14px 22px;border-radius:0;text-decoration:none;font-weight:600">Me connecter</a></p>
<p style="font-size:13px;color:#61584D">Si vous n'avez rien demandé, ignorez cet e-mail.</p></div>`,
  };
}

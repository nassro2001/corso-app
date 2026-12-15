import { Logger } from '@nestjs/common';
import nodemailer, { type Transporter } from 'nodemailer';
import type { IdentityConfig } from '../identity.config.js';
import { maskDestination } from '../contact.js';
import type { MessageSender } from './senders.js';

type SmtpConfig = Extract<IdentityConfig['email'], { provider: 'smtp' }>;

/**
 * Envoi des codes par e-mail via un serveur SMTP : Mailpit en développement
 * (fausse boîte, http://localhost:8025), un fournisseur réel en production.
 */
export class SmtpEmailSender implements MessageSender {
  private readonly logger = new Logger('E-mail SMTP');
  private readonly transport: Transporter;

  constructor(
    private readonly config: SmtpConfig,
    transport?: Transporter,
  ) {
    this.transport =
      transport ??
      nodemailer.createTransport({
        host: config.host,
        port: config.port,
        secure: config.secure,
        auth: config.user
          ? { user: config.user, pass: config.password }
          : undefined,
        connectionTimeout: 10_000,
        greetingTimeout: 10_000,
        socketTimeout: 15_000,
      });
  }

  /** `text` est le message du code (otpMessage) : il est mis en page ici. */
  async send(to: string, text: string): Promise<void> {
    const email = otpEmail(text);
    try {
      await this.transport.sendMail({
        from: this.config.from,
        to,
        subject: email.subject,
        text: email.text,
        html: email.html,
      });
    } catch (error) {
      // Pas de contenu dans les journaux : il contient le code.
      this.logger.error(
        `Échec d'envoi vers ${maskDestination(to)} : ${(error as Error).message}`,
      );
      throw new Error('Envoi de l’e-mail impossible');
    }
  }
}

const escapeHtml = (value: string) =>
  value.replace(
    /[&<>"']/g,
    (c) =>
      ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[
        c
      ]!,
  );

/** E-mail du code de connexion : objet, version texte et version HTML. */
export function otpEmail(message: string): {
  subject: string;
  text: string;
  html: string;
} {
  const code = /\b(\d{6})\b/.exec(message)?.[1];
  if (!code) throw new Error('Message de code sans code');
  const digits = code.split('').join('&nbsp;');

  const text = [
    'Bonjour,',
    '',
    `Votre code de connexion CORSO est : ${code}`,
    '',
    'Il expire dans 10 minutes et ne sert qu’une fois.',
    'Ne le communiquez à personne : CORSO ne vous le demandera jamais.',
    '',
    'Si vous n’avez pas demandé ce code, ignorez simplement cet e-mail.',
    '',
    'CORSO — Commandez un camion en quelques minutes.',
  ].join('\n');

  // Mise en page en tableaux et styles en ligne : la seule forme que
  // tous les logiciels de messagerie affichent correctement.
  const html = `<!doctype html>
<html lang="fr">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>${escapeHtml(`Votre code CORSO : ${code}`)}</title></head>
<body style="margin:0;padding:0;background:#F6F5F2;">
<div style="display:none;max-height:0;overflow:hidden;">Votre code de connexion : ${code}. Il expire dans 10 minutes.</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F6F5F2;">
<tr><td align="center" style="padding:32px 16px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#FFFFFF;border-radius:20px;overflow:hidden;">
<tr><td style="background:#F96500;height:6px;font-size:0;line-height:0;">&nbsp;</td></tr>
<tr><td style="padding:32px 32px 8px;font-family:Arial,Helvetica,sans-serif;">
<span style="font-size:26px;font-weight:900;font-style:italic;letter-spacing:1px;color:#0D2743;">COR</span><span style="font-size:26px;font-weight:900;font-style:italic;letter-spacing:1px;color:#F96500;">SO</span>
</td></tr>
<tr><td style="padding:16px 32px 0;font-family:Arial,Helvetica,sans-serif;color:#0D2743;">
<h1 style="margin:0 0 12px;font-size:22px;line-height:1.3;">Votre code de connexion</h1>
<p style="margin:0;font-size:15px;line-height:1.5;color:#6B6A68;">Saisissez ce code dans l’appli CORSO pour vous connecter.</p>
</td></tr>
<tr><td align="center" style="padding:24px 32px;">
<div style="background:#FFF3EA;border-radius:16px;padding:20px 12px;font-family:'Courier New',Courier,monospace;font-size:34px;font-weight:700;letter-spacing:6px;color:#0D2743;">${digits}</div>
</td></tr>
<tr><td style="padding:0 32px 8px;font-family:Arial,Helvetica,sans-serif;font-size:14px;line-height:1.5;color:#6B6A68;">
Il expire dans <strong style="color:#0D2743;">10 minutes</strong> et ne sert qu’une fois.<br>
<strong style="color:#B84A00;">Ne le communiquez à personne</strong> : CORSO ne vous le demandera jamais.
</td></tr>
<tr><td style="padding:16px 32px 32px;font-family:Arial,Helvetica,sans-serif;font-size:13px;line-height:1.5;color:#6B6A68;">
Vous n’avez pas demandé ce code ? Ignorez simplement cet e-mail : personne ne peut se connecter sans lui.
</td></tr>
</table>
<p style="margin:16px 0 0;font-family:Arial,Helvetica,sans-serif;font-size:12px;color:#6B6A68;">CORSO — Commandez un camion en quelques minutes, partout en Côte d’Ivoire.</p>
</td></tr>
</table>
</body>
</html>`;

  return { subject: `Votre code CORSO : ${code}`, text, html };
}

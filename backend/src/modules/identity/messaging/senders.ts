import { Logger } from '@nestjs/common';
import type { IdentityConfig } from '../identity.config.js';
import { maskDestination } from '../contact.js';

export const SMS_SENDER = Symbol('SMS_SENDER');
export const EMAIL_SENDER = Symbol('EMAIL_SENDER');

export interface MessageSender {
  send(to: string, text: string): Promise<void>;
}

export function otpMessage(code: string): string {
  return (
    `CORSO : votre code de connexion est ${code}. ` +
    'Il expire dans 10 min. Ne le communiquez à personne.'
  );
}

/**
 * Développement seulement : écrit le message dans les journaux du serveur.
 * Interdit en production (voir loadIdentityConfig).
 */
export class ConsoleSender implements MessageSender {
  private readonly logger = new Logger('Messages (dev)');

  constructor(private readonly channel: 'SMS' | 'E-mail') {}

  async send(to: string, text: string): Promise<void> {
    this.logger.warn(`${this.channel} pour ${maskDestination(to)} : ${text}`);
  }
}

/**
 * API SMS d'Orange (developer.orange.com, offre « SMS Côte d'Ivoire ») :
 * 1. jeton OAuth2 « client credentials », mis en cache jusqu'à expiration ;
 * 2. envoi via smsmessaging/v1/outbound/{expéditeur}/requests.
 */
export class OrangeSmsSender implements MessageSender {
  private readonly logger = new Logger('SMS Orange');
  private token: { value: string; expiresAt: number } | null = null;

  constructor(
    private readonly config: Extract<
      IdentityConfig['sms'],
      { provider: 'orange' }
    >,
    private readonly fetchFn: typeof fetch = fetch,
    private readonly baseUrl = 'https://api.orange.com',
  ) {}

  async send(to: string, text: string): Promise<void> {
    const sender = `tel:${this.config.senderNumber}`;
    const response = await this.fetchFn(
      `${this.baseUrl}/smsmessaging/v1/outbound/${encodeURIComponent(sender)}/requests`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${await this.accessToken()}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          outboundSMSMessageRequest: {
            address: `tel:${to}`,
            senderAddress: sender,
            ...(this.config.senderName
              ? { senderName: this.config.senderName }
              : {}),
            outboundSMSTextMessage: { message: text },
          },
        }),
        signal: AbortSignal.timeout(10_000),
      },
    );
    if (!response.ok) {
      if (response.status === 401) this.token = null;
      // Pas de contenu du message dans les journaux : il contient le code.
      this.logger.error(
        `Échec d'envoi vers ${maskDestination(to)} : HTTP ${response.status}`,
      );
      throw new Error(`Orange SMS : HTTP ${response.status}`);
    }
  }

  private async accessToken(): Promise<string> {
    if (this.token && Date.now() < this.token.expiresAt)
      return this.token.value;
    const basic = Buffer.from(
      `${this.config.clientId}:${this.config.clientSecret}`,
    ).toString('base64');
    const response = await this.fetchFn(`${this.baseUrl}/oauth/v3/token`, {
      method: 'POST',
      headers: {
        Authorization: `Basic ${basic}`,
        'Content-Type': 'application/x-www-form-urlencoded',
        Accept: 'application/json',
      },
      body: 'grant_type=client_credentials',
      signal: AbortSignal.timeout(10_000),
    });
    if (!response.ok) {
      throw new Error(`Orange OAuth : HTTP ${response.status}`);
    }
    const body = (await response.json()) as {
      access_token: string;
      expires_in: number;
    };
    // Marge de 60 s pour ne jamais utiliser un jeton sur le point d'expirer.
    this.token = {
      value: body.access_token,
      expiresAt: Date.now() + (body.expires_in - 60) * 1000,
    };
    return this.token.value;
  }
}

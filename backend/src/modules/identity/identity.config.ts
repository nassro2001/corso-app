import { generateKeyPair, exportPKCS8, exportSPKI } from 'jose';
import { randomBytes } from 'node:crypto';

export const IDENTITY_CONFIG = Symbol('IDENTITY_CONFIG');

export interface IdentityConfig {
  production: boolean;
  /** Clés ES256 (PEM) qui signent et vérifient les jetons d'accès. */
  jwtPrivateKeyPem: string;
  jwtPublicKeyPem: string;
  jwtIssuer: string;
  accessTokenTtlSeconds: number;
  /** Une session inutilisée pendant ce délai expire (renouvelée à chaque usage). */
  sessionTtlDays: number;
  /** Secret mélangé aux codes avant hachage. */
  otpPepper: string;
  otpTtlSeconds: number;
  otpMaxAttempts: number;
  otpResendSeconds: number;
  otpMaxPerHour: number;
  sms:
    | { provider: 'console' }
    | {
        provider: 'orange';
        clientId: string;
        clientSecret: string;
        /** Numéro expéditeur de l'offre Orange, ex. +2250000 */
        senderNumber: string;
        senderName?: string;
      };
}

function required(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Variable d'environnement manquante : ${name}`);
  return value;
}

/**
 * Lit la configuration. En production, les secrets sont obligatoires ; en
 * développement, des valeurs temporaires sont générées (les sessions ne
 * survivent alors pas à un redémarrage du serveur).
 */
export async function loadIdentityConfig(): Promise<IdentityConfig> {
  const production = process.env.NODE_ENV === 'production';
  let privateKey = process.env.JWT_PRIVATE_KEY?.replace(/\\n/g, '\n');
  let publicKey = process.env.JWT_PUBLIC_KEY?.replace(/\\n/g, '\n');
  let pepper = process.env.OTP_PEPPER;

  if (!privateKey || !publicKey || !pepper) {
    if (production) {
      required('JWT_PRIVATE_KEY');
      required('JWT_PUBLIC_KEY');
      required('OTP_PEPPER');
    }
    if (!privateKey || !publicKey) {
      const pair = await generateKeyPair('ES256', { extractable: true });
      privateKey = await exportPKCS8(pair.privateKey);
      publicKey = await exportSPKI(pair.publicKey);
    }
    pepper ??= randomBytes(32).toString('base64url');
  }

  const provider = process.env.SMS_PROVIDER ?? 'console';
  if (production && provider === 'console') {
    throw new Error('SMS_PROVIDER=console est interdit en production');
  }

  return {
    production,
    jwtPrivateKeyPem: privateKey,
    jwtPublicKeyPem: publicKey,
    jwtIssuer: 'corso',
    accessTokenTtlSeconds: 15 * 60,
    sessionTtlDays: 30,
    otpPepper: pepper,
    otpTtlSeconds: 10 * 60,
    otpMaxAttempts: 5,
    otpResendSeconds: 30,
    otpMaxPerHour: 5,
    sms:
      provider === 'orange'
        ? {
            provider: 'orange',
            clientId: required('ORANGE_SMS_CLIENT_ID'),
            clientSecret: required('ORANGE_SMS_CLIENT_SECRET'),
            senderNumber: required('ORANGE_SMS_SENDER_NUMBER'),
            senderName: process.env.ORANGE_SMS_SENDER_NAME,
          }
        : { provider: 'console' },
  };
}

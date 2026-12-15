import { createHmac, randomInt, timingSafeEqual } from 'node:crypto';

/** Code à 6 chiffres tiré par le générateur cryptographique du système. */
export function generateOtpCode(): string {
  return randomInt(0, 1_000_000).toString().padStart(6, '0');
}

/**
 * Empreinte du code : HMAC-SHA256 avec un secret du serveur (« poivre »).
 * Lié à la destination pour qu'un code ne vaille que pour ce numéro.
 */
export function hashOtpCode(
  pepper: string,
  destination: string,
  code: string,
): string {
  return createHmac('sha256', pepper)
    .update(`${destination}:${code}`)
    .digest('hex');
}

/** Comparaison à temps constant : la durée ne révèle rien du code. */
export function otpMatches(expectedHash: string, actualHash: string): boolean {
  const a = Buffer.from(expectedHash, 'hex');
  const b = Buffer.from(actualHash, 'hex');
  return a.length === b.length && timingSafeEqual(a, b);
}

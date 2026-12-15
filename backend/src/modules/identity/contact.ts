/**
 * Numéros ivoiriens : 10 chiffres ; mobiles 01 (Moov), 05 (MTN), 07 (Orange).
 * Accepte « 07 08 12 34 56 », « 0708123456 », « +2250708123456 »,
 * « 002250708123456 » ; renvoie le format E.164 « +2250708123456 » ou null.
 */
export function normalizeIvorianMobile(input: string): string | null {
  let digits = input.replace(/[\s.\-()]/g, '');
  if (digits.startsWith('+225')) digits = digits.slice(4);
  else if (digits.startsWith('00225')) digits = digits.slice(5);
  else if (digits.startsWith('225') && digits.length === 13) {
    digits = digits.slice(3);
  }
  return /^(01|05|07)\d{8}$/.test(digits) ? `+225${digits}` : null;
}

export function normalizeEmail(input: string): string | null {
  const email = input.trim().toLowerCase();
  return email.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)
    ? email
    : null;
}

/** « +225 07 •• •• 56 » : pour les journaux, jamais le numéro complet. */
export function maskDestination(destination: string): string {
  if (destination.startsWith('+225')) {
    const d = destination.slice(4);
    return `+225 ${d.slice(0, 2)} •• •• ${d.slice(8)}`;
  }
  const [user, domain] = destination.split('@');
  return `${user.slice(0, 1)}•••@${domain}`;
}

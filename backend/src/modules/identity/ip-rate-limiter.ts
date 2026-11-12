import { TooManyRequests } from './auth.service.js';

/**
 * Limite le nombre d'appels par adresse IP sur une fenêtre de temps
 * (en mémoire : suffisant pour un seul serveur ; à passer sur Redis si
 * plusieurs instances).
 */
export class IpRateLimiter {
  private readonly hits = new Map<string, { count: number; resetAt: number }>();

  constructor(
    private readonly limit: number,
    private readonly windowMs: number,
    private readonly now: () => number = Date.now,
  ) {}

  check(ip: string | null): void {
    const key = ip ?? 'inconnue';
    const t = this.now();
    const entry = this.hits.get(key);
    if (!entry || entry.resetAt <= t) {
      if (this.hits.size > 10_000) this.purge(t);
      this.hits.set(key, { count: 1, resetAt: t + this.windowMs });
      return;
    }
    entry.count += 1;
    if (entry.count > this.limit) {
      throw new TooManyRequests(Math.ceil((entry.resetAt - t) / 1000));
    }
  }

  private purge(t: number): void {
    for (const [key, entry] of this.hits) {
      if (entry.resetAt <= t) this.hits.delete(key);
    }
  }
}

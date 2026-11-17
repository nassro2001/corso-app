import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';
import type { VehicleCategory } from '../../shared/domain/vehicle-category.js';
import type { LatLng, RouteResult } from './routing.js';
import type { Quote } from './pricing.types.js';

/** Devis retenu pour une commande : prix et trajet, tels que calculés. */
export interface TakenQuote {
  quoteId: string;
  price: number;
  commission: number;
  handlers: number;
  from: LatLng;
  to: LatLng;
  distanceM: number;
  durationS: number;
}

export type TakeQuoteError =
  'DEVIS_INTROUVABLE' | 'DEVIS_EXPIRE' | 'DEVIS_DEJA_UTILISE';

/** Carnet des devis (schéma « pricing ») : enregistrement et utilisation. */
@Injectable()
export class QuoteBook {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  async save(input: {
    userId: string;
    from: LatLng;
    to: LatLng;
    route: RouteResult;
    handlers: number;
    urgent: boolean;
    quotes: Quote[];
    ttlMinutes: number;
  }): Promise<{ id: string; expiresAt: Date }> {
    const { rows } = await this.pool.query<{ id: string; expires_at: Date }>(
      `INSERT INTO pricing.quotes
         (user_id, from_lat, from_lng, to_lat, to_lng, distance_m, duration_s,
          route_source, handlers, urgent, prices, expires_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11,
               now() + make_interval(mins => $12))
       RETURNING id, expires_at`,
      [
        input.userId,
        input.from.lat,
        input.from.lng,
        input.to.lat,
        input.to.lng,
        Math.round(input.route.distanceKm * 1000),
        input.route.durationMin * 60,
        input.route.source,
        input.handlers,
        input.urgent,
        JSON.stringify(
          Object.fromEntries(
            input.quotes.map((q) => [
              q.category,
              { price: q.price, commission: q.commission },
            ]),
          ),
        ),
        input.ttlMinutes,
      ],
    );
    return { id: rows[0].id, expiresAt: rows[0].expires_at };
  }

  /**
   * Réserve le devis pour une commande : une seule fois, par son auteur,
   * avant expiration. Renvoie le prix du véhicule choisi. La réservation est
   * atomique : deux commandes simultanées ne peuvent pas utiliser le même devis.
   */
  async take(
    quoteId: string,
    userId: string,
    vehicle: VehicleCategory,
  ): Promise<TakenQuote | TakeQuoteError> {
    const { rows } = await this.pool.query<{
      prices: Record<string, { price: number; commission: number }>;
      handlers: number;
      from_lat: number;
      from_lng: number;
      to_lat: number;
      to_lng: number;
      distance_m: number;
      duration_s: number;
    }>(
      `UPDATE pricing.quotes SET used_at = now()
        WHERE id = $1 AND user_id = $2 AND used_at IS NULL
          AND expires_at > now() AND prices ? $3
        RETURNING prices, handlers, from_lat, from_lng, to_lat, to_lng,
                  distance_m, duration_s`,
      [quoteId, userId, vehicle],
    );
    const row = rows[0];
    if (!row) {
      const why = await this.pool.query<{ used: boolean }>(
        `SELECT used_at IS NOT NULL AS used FROM pricing.quotes
          WHERE id = $1 AND user_id = $2 AND prices ? $3`,
        [quoteId, userId, vehicle],
      );
      if (!why.rows[0]) return 'DEVIS_INTROUVABLE';
      return why.rows[0].used ? 'DEVIS_DEJA_UTILISE' : 'DEVIS_EXPIRE';
    }
    const option = row.prices[vehicle];
    return {
      quoteId,
      price: option.price,
      commission: option.commission,
      handlers: row.handlers,
      from: { lat: row.from_lat, lng: row.from_lng },
      to: { lat: row.to_lat, lng: row.to_lng },
      distanceM: row.distance_m,
      durationS: row.duration_s,
    };
  }

  /** Commande refusée après réservation : le devis redevient utilisable. */
  async release(quoteId: string): Promise<void> {
    await this.pool.query(
      'UPDATE pricing.quotes SET used_at = NULL WHERE id = $1',
      [quoteId],
    );
  }
}

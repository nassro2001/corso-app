import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';
import type { GoodsType } from '../../shared/domain/goods.js';
import type { VehicleCategory } from '../../shared/domain/vehicle-category.js';
import type { PricedOffer, PricingSettings } from './offer-pricing.js';
import type { LatLng, RouteResult } from './routing.js';

export interface OfferRequestInput {
  userId: string;
  from: LatLng;
  to: LatLng;
  goods: GoodsType;
  vehicle: VehicleCategory;
  handlers: number;
  scheduledAt: Date | null;
  route: RouteResult;
  ttlMinutes: number;
}

/** Offre retenue pour une commande : tout vient du serveur. */
export interface TakenOffer {
  offerId: string;
  carrierId: string;
  carrierName: string;
  vehicle: VehicleCategory;
  goods: GoodsType;
  price: number;
  commission: number;
  handlers: number;
  from: LatLng;
  to: LatLng;
  distanceM: number;
  durationS: number;
  scheduledAt: Date | null;
}

export type TakeOfferError =
  | 'OFFRE_INTROUVABLE'
  | 'OFFRE_EXPIREE'
  /** Cette offre a déjà été commandée (double appui). */
  | 'OFFRE_DEJA_COMMANDEE'
  /** Une autre offre de la même demande a été commandée. */
  | 'DEMANDE_DEJA_UTILISEE';

/** Demandes et offres (schéma « pricing »). */
@Injectable()
export class OfferBook {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  async settings(): Promise<PricingSettings> {
    const { rows } = await this.pool.query<{
      commission_rate: string;
      free_waiting_minutes: number;
      rounding_step: number;
    }>(
      'SELECT commission_rate, free_waiting_minutes, rounding_step FROM pricing.settings',
    );
    return {
      commissionRate: Number(rows[0].commission_rate),
      freeWaitingMinutes: rows[0].free_waiting_minutes,
      roundingStep: rows[0].rounding_step,
    };
  }

  /** Enregistre la demande et ses offres ; renvoie les identifiants. */
  async save(
    request: OfferRequestInput,
    offers: PricedOffer[],
  ): Promise<{ id: string; expiresAt: Date; offerIds: string[] }> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query<{ id: string; expires_at: Date }>(
        `INSERT INTO pricing.offer_requests
           (user_id, from_lat, from_lng, to_lat, to_lng, goods, vehicle,
            handlers, scheduled_at, distance_m, duration_s, route_source,
            expires_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12,
                 now() + make_interval(mins => $13))
         RETURNING id, expires_at`,
        [
          request.userId,
          request.from.lat,
          request.from.lng,
          request.to.lat,
          request.to.lng,
          request.goods,
          request.vehicle,
          request.handlers,
          request.scheduledAt,
          Math.round(request.route.distanceKm * 1000),
          request.route.durationMin * 60,
          request.route.source,
          request.ttlMinutes,
        ],
      );
      const offerIds: string[] = [];
      for (const o of offers) {
        const saved = await client.query<{ id: string }>(
          `INSERT INTO pricing.offers
             (request_id, carrier_id, carrier_name, vehicle, transport,
              handling, waiting_per_15min, price, commission)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING id`,
          [
            rows[0].id,
            o.carrierId,
            o.carrierName,
            o.vehicle,
            o.transport,
            o.handling,
            o.waitingPer15Min,
            o.price,
            o.commission,
          ],
        );
        offerIds.push(saved.rows[0].id);
      }
      await client.query('COMMIT');
      return { id: rows[0].id, expiresAt: rows[0].expires_at, offerIds };
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  /**
   * Retient une offre pour une commande : par l'auteur de la demande, avant
   * expiration, une seule fois. Atomique : deux commandes simultanées ne
   * peuvent pas partir de la même demande.
   */
  async take(
    offerId: string,
    userId: string,
  ): Promise<TakenOffer | TakeOfferError> {
    const { rows } = await this.pool.query<{
      carrier_id: string;
      carrier_name: string;
      vehicle: VehicleCategory;
      goods: GoodsType;
      price: number;
      commission: number;
      handlers: number;
      from_lat: number;
      from_lng: number;
      to_lat: number;
      to_lng: number;
      distance_m: number;
      duration_s: number;
      scheduled_at: Date | null;
    }>(
      `UPDATE pricing.offer_requests r
          SET used_at = now(), chosen_offer_id = o.id
         FROM pricing.offers o
        WHERE o.id = $1 AND o.request_id = r.id AND r.user_id = $2
          AND r.used_at IS NULL AND r.expires_at > now()
        RETURNING o.carrier_id, o.carrier_name, o.vehicle, r.goods, o.price,
                  o.commission, r.handlers, r.from_lat, r.from_lng, r.to_lat,
                  r.to_lng, r.distance_m, r.duration_s, r.scheduled_at`,
      [offerId, userId],
    );
    const row = rows[0];
    if (!row) {
      const why = await this.pool.query<{ used: boolean; same: boolean }>(
        `SELECT r.used_at IS NOT NULL AS used,
                r.chosen_offer_id IS NOT DISTINCT FROM o.id AS same
           FROM pricing.offers o
           JOIN pricing.offer_requests r ON r.id = o.request_id
          WHERE o.id = $1 AND r.user_id = $2`,
        [offerId, userId],
      );
      if (!why.rows[0]) return 'OFFRE_INTROUVABLE';
      if (!why.rows[0].used) return 'OFFRE_EXPIREE';
      return why.rows[0].same
        ? 'OFFRE_DEJA_COMMANDEE'
        : 'DEMANDE_DEJA_UTILISEE';
    }
    return {
      offerId,
      carrierId: row.carrier_id,
      carrierName: row.carrier_name,
      vehicle: row.vehicle,
      goods: row.goods,
      price: row.price,
      commission: row.commission,
      handlers: row.handlers,
      from: { lat: row.from_lat, lng: row.from_lng },
      to: { lat: row.to_lat, lng: row.to_lng },
      distanceM: row.distance_m,
      durationS: row.duration_s,
      scheduledAt: row.scheduled_at,
    };
  }

  /** Commande qui n'a pas pu être créée : la demande redevient utilisable. */
  async release(offerId: string): Promise<void> {
    await this.pool.query(
      `UPDATE pricing.offer_requests SET used_at = NULL, chosen_offer_id = NULL
        WHERE chosen_offer_id = $1`,
      [offerId],
    );
  }
}

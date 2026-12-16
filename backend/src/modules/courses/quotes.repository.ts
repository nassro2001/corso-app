import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';

export type QuoteStatus = 'OPEN' | 'CANCELLED' | 'CLOSED';

export interface QuoteRow {
  id: string;
  client_id: string;
  status: QuoteStatus;
  pickup_label: string;
  pickup_lat: number;
  pickup_lng: number;
  dropoff_name: string;
  dropoff_area: string;
  dropoff_lat: number;
  dropoff_lng: number;
  goods: string;
  vehicle: string | null;
  trips: number;
  handlers: number;
  scheduled_at: Date | null;
  description: string;
  created_at: Date;
  updated_at: Date;
  photo_ids: string[];
}

export interface NewQuote {
  clientId: string;
  pickupLabel: string;
  pickupLat: number;
  pickupLng: number;
  dropoffName: string;
  dropoffArea: string;
  dropoffLat: number;
  dropoffLng: number;
  goods: string;
  vehicle: string | null;
  trips: number;
  handlers: number;
  scheduledAt: Date | null;
  description: string;
  photoIds: string[];
}

const COLUMNS = `id, client_id, status, pickup_label, pickup_lat, pickup_lng,
  dropoff_name, dropoff_area, dropoff_lat, dropoff_lng, goods, vehicle, trips,
  handlers, scheduled_at, description, created_at, updated_at,
  (SELECT coalesce(array_agg(p.id ORDER BY p.created_at, p.id), '{}')
     FROM courses.goods_photos p WHERE p.quote_request_id = q.id) AS photo_ids`;

/** Demandes de devis (schéma « courses »). */
@Injectable()
export class QuotesRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /** Crée la demande et y rattache les photos, en une transaction. */
  async create(quote: NewQuote): Promise<QuoteRow> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO courses.quote_requests
           (client_id, pickup_label, pickup_lat, pickup_lng, dropoff_name,
            dropoff_area, dropoff_lat, dropoff_lng, goods, vehicle, trips,
            handlers, scheduled_at, description)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)
         RETURNING id`,
        [
          quote.clientId,
          quote.pickupLabel,
          quote.pickupLat,
          quote.pickupLng,
          quote.dropoffName,
          quote.dropoffArea,
          quote.dropoffLat,
          quote.dropoffLng,
          quote.goods,
          quote.vehicle,
          quote.trips,
          quote.handlers,
          quote.scheduledAt,
          quote.description,
        ],
      );
      const id = rows[0].id;
      if (quote.photoIds.length) {
        await client.query(
          `UPDATE courses.goods_photos SET quote_request_id = $1
            WHERE id = ANY($2::uuid[]) AND owner_id = $3
              AND course_id IS NULL AND quote_request_id IS NULL`,
          [id, quote.photoIds, quote.clientId],
        );
      }
      const created = await client.query<QuoteRow>(
        `SELECT ${COLUMNS} FROM courses.quote_requests q WHERE id = $1`,
        [id],
      );
      await client.query('COMMIT');
      return created.rows[0];
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  async countOpen(clientId: string): Promise<number> {
    const { rows } = await this.pool.query<{ n: string }>(
      `SELECT count(*) AS n FROM courses.quote_requests
        WHERE client_id = $1 AND status = 'OPEN'`,
      [clientId],
    );
    return Number(rows[0].n);
  }

  /** Demandes du client, la plus récente d'abord. */
  async mine(clientId: string): Promise<QuoteRow[]> {
    const { rows } = await this.pool.query<QuoteRow>(
      `SELECT ${COLUMNS} FROM courses.quote_requests q
        WHERE client_id = $1 ORDER BY created_at DESC LIMIT 50`,
      [clientId],
    );
    return rows;
  }

  async find(id: string, clientId: string): Promise<QuoteRow | null> {
    const { rows } = await this.pool.query<QuoteRow>(
      `SELECT ${COLUMNS} FROM courses.quote_requests q
        WHERE id = $1 AND client_id = $2`,
      [id, clientId],
    );
    return rows[0] ?? null;
  }

  /** Retire une demande encore ouverte ; `null` si elle ne l'est plus. */
  async cancel(id: string, clientId: string): Promise<QuoteRow | null> {
    const { rowCount } = await this.pool.query(
      `UPDATE courses.quote_requests
          SET status = 'CANCELLED', updated_at = now()
        WHERE id = $1 AND client_id = $2 AND status = 'OPEN'`,
      [id, clientId],
    );
    return rowCount ? this.find(id, clientId) : null;
  }
}

import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';

export interface SavedPlaceRow {
  id: string;
  label: string;
  name: string;
  area: string;
  lat: number;
  lng: number;
  created_at: Date;
}

export interface NewSavedPlace {
  label: string;
  name: string;
  area: string;
  lat: number;
  lng: number;
}

const COLUMNS = 'id, label, name, area, lat, lng, created_at';

/** Adresses enregistrées (schéma « pricing »). */
@Injectable()
export class SavedPlacesRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /** Dans l'ordre d'ajout. */
  async list(userId: string): Promise<SavedPlaceRow[]> {
    const { rows } = await this.pool.query<SavedPlaceRow>(
      `SELECT ${COLUMNS} FROM pricing.saved_places
        WHERE user_id = $1 ORDER BY created_at, id`,
      [userId],
    );
    return rows;
  }

  /**
   * Ajoute l'adresse si le client en a moins de [max] ; `null` sinon.
   * Le verrou sur le compte évite deux ajouts simultanés au-delà de la limite.
   */
  async add(
    userId: string,
    place: NewSavedPlace,
    max: number,
  ): Promise<SavedPlaceRow | null> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      await client.query('SELECT pg_advisory_xact_lock(hashtext($1))', [
        `saved_places:${userId}`,
      ]);
      const { rows: count } = await client.query<{ n: string }>(
        'SELECT count(*) AS n FROM pricing.saved_places WHERE user_id = $1',
        [userId],
      );
      if (Number(count[0].n) >= max) {
        await client.query('ROLLBACK');
        return null;
      }
      const { rows } = await client.query<SavedPlaceRow>(
        `INSERT INTO pricing.saved_places (user_id, label, name, area, lat, lng)
         VALUES ($1, $2, $3, $4, $5, $6) RETURNING ${COLUMNS}`,
        [userId, place.label, place.name, place.area, place.lat, place.lng],
      );
      await client.query('COMMIT');
      return rows[0];
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  async rename(
    id: string,
    userId: string,
    label: string,
  ): Promise<SavedPlaceRow | null> {
    const { rows } = await this.pool.query<SavedPlaceRow>(
      `UPDATE pricing.saved_places SET label = $3, updated_at = now()
        WHERE id = $1 AND user_id = $2 RETURNING ${COLUMNS}`,
      [id, userId, label],
    );
    return rows[0] ?? null;
  }

  async remove(id: string, userId: string): Promise<boolean> {
    const { rowCount } = await this.pool.query(
      'DELETE FROM pricing.saved_places WHERE id = $1 AND user_id = $2',
      [id, userId],
    );
    return (rowCount ?? 0) > 0;
  }
}

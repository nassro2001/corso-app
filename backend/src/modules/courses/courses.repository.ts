import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';
import { CourseStatus } from './course-status.js';

export interface CourseRow {
  id: string;
  client_id: string;
  /** Offre choisie ; null pour les commandes d'avant les offres. */
  offer_id: string | null;
  carrier_name: string | null;
  goods: string | null;
  vehicle: string;
  price: number;
  handlers: number;
  pickup_label: string;
  pickup_lat: number;
  pickup_lng: number;
  dropoff_name: string;
  dropoff_area: string;
  dropoff_landmark: string;
  dropoff_lat: number;
  dropoff_lng: number;
  distance_m: number;
  duration_s: number;
  scheduled_at: Date | null;
  delivery_code: string;
  status: CourseStatus;
  cancel_reason: string | null;
  created_at: Date;
  updated_at: Date;
  /** Photos de la marchandise, dans l'ordre d'envoi. */
  photo_ids: string[];
}

const COLUMNS = `id, client_id, offer_id, carrier_name, goods, vehicle, price, handlers,
  pickup_label, pickup_lat, pickup_lng, dropoff_name, dropoff_area,
  dropoff_landmark, dropoff_lat, dropoff_lng, distance_m, duration_s,
  scheduled_at, delivery_code, status, cancel_reason, created_at, updated_at,
  (SELECT coalesce(array_agg(p.id ORDER BY p.created_at, p.id), '{}')
     FROM courses.goods_photos p WHERE p.course_id = courses.id) AS photo_ids`;

export interface NewCourse {
  clientId: string;
  offerId: string;
  carrierId: string;
  carrierName: string;
  goods: string;
  vehicle: string;
  price: number;
  commission: number;
  handlers: number;
  pickupLabel: string;
  pickupLat: number;
  pickupLng: number;
  dropoffName: string;
  dropoffArea: string;
  dropoffLandmark: string;
  dropoffLat: number;
  dropoffLng: number;
  distanceM: number;
  durationS: number;
  scheduledAt: Date | null;
  deliveryCode: string;
  /** Photos envoyées avant (POST /api/photos), rattachées à la course. */
  photoIds: string[];
}

/** Accès SQL du module (schéma « courses » uniquement). */
@Injectable()
export class CoursesRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /** Crée la course, directement en recherche de transporteur. */
  async create(course: NewCourse): Promise<CourseRow> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query<CourseRow>(
        `INSERT INTO courses.courses
           (client_id, offer_id, carrier_id, carrier_name, goods, vehicle, price, commission, handlers,
            pickup_label, pickup_lat, pickup_lng, dropoff_name, dropoff_area,
            dropoff_landmark, dropoff_lat, dropoff_lng, distance_m, duration_s,
            scheduled_at, delivery_code, status)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14,
                 $15, $16, $17, $18, $19, $20, $21, $22)
         RETURNING ${COLUMNS}`,
        [
          course.clientId,
          course.offerId,
          course.carrierId,
          course.carrierName,
          course.goods,
          course.vehicle,
          course.price,
          course.commission,
          course.handlers,
          course.pickupLabel,
          course.pickupLat,
          course.pickupLng,
          course.dropoffName,
          course.dropoffArea,
          course.dropoffLandmark,
          course.dropoffLat,
          course.dropoffLng,
          course.distanceM,
          course.durationS,
          course.scheduledAt,
          course.deliveryCode,
          CourseStatus.Searching,
        ],
      );
      await client.query(
        `INSERT INTO courses.status_history (course_id, status, actor)
         VALUES ($1, $2, 'client'), ($1, $3, 'system')`,
        [rows[0].id, CourseStatus.Created, CourseStatus.Searching],
      );
      if (course.photoIds.length === 0) {
        await client.query('COMMIT');
        return rows[0];
      }
      await client.query(
        `UPDATE courses.goods_photos SET course_id = $1
          WHERE id = ANY($2::uuid[]) AND owner_id = $3 AND course_id IS NULL
            AND quote_request_id IS NULL`,
        [rows[0].id, course.photoIds, course.clientId],
      );
      const withPhotos = await client.query<CourseRow>(
        `SELECT ${COLUMNS} FROM courses.courses WHERE id = $1`,
        [rows[0].id],
      );
      await client.query('COMMIT');
      return withPhotos.rows[0];
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  async findForClient(id: string, clientId: string): Promise<CourseRow | null> {
    const { rows } = await this.pool.query<CourseRow>(
      `SELECT ${COLUMNS} FROM courses.courses WHERE id = $1 AND client_id = $2`,
      [id, clientId],
    );
    return rows[0] ?? null;
  }

  async findByOffer(
    offerId: string,
    clientId: string,
  ): Promise<CourseRow | null> {
    const { rows } = await this.pool.query<CourseRow>(
      `SELECT ${COLUMNS} FROM courses.courses WHERE offer_id = $1 AND client_id = $2`,
      [offerId, clientId],
    );
    return rows[0] ?? null;
  }

  async listForClient(clientId: string, limit: number): Promise<CourseRow[]> {
    const { rows } = await this.pool.query<CourseRow>(
      `SELECT ${COLUMNS} FROM courses.courses WHERE client_id = $1
        ORDER BY created_at DESC LIMIT $2`,
      [clientId, limit],
    );
    return rows;
  }

  /**
   * Change le statut si la course est toujours dans l'un des statuts
   * [from] (verrou optimiste) ; `null` sinon.
   */
  async transition(input: {
    id: string;
    clientId: string;
    from: CourseStatus[];
    to: CourseStatus;
    actor: 'client' | 'carrier' | 'operator' | 'system';
    reason?: string | null;
  }): Promise<CourseRow | null> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query<CourseRow>(
        `UPDATE courses.courses
            SET status = $3, updated_at = now(),
                cancel_reason = CASE WHEN $3 = 'CANCELLED' THEN $4 ELSE cancel_reason END
          WHERE id = $1 AND client_id = $2 AND status = ANY($5::text[])
          RETURNING ${COLUMNS}`,
        [input.id, input.clientId, input.to, input.reason ?? null, input.from],
      );
      if (rows[0]) {
        await client.query(
          `INSERT INTO courses.status_history (course_id, status, actor, note)
           VALUES ($1, $2, $3, $4)`,
          [input.id, input.to, input.actor, input.reason ?? null],
        );
      }
      await client.query('COMMIT');
      return rows[0] ?? null;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }
}

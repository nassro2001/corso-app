import { Inject, Injectable, OnModuleInit } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';
import {
  AccountDeletion,
  type AccountDeletionStep,
  type DeletionBlocker,
} from '../identity/index.js';
import { CourseStatus } from './course-status.js';

/** Statuts où la course engage un transporteur ou de l'argent. */
const BLOCKING = [
  CourseStatus.Accepted,
  CourseStatus.EnRoute,
  CourseStatus.ArrivedAtPickup,
  CourseStatus.Loaded,
  CourseStatus.Delivered,
  CourseStatus.Disputed,
];
/** Statuts annulés d'office à la suppression du compte. */
const WAITING = [CourseStatus.Created, CourseStatus.Searching];

/**
 * Suppression de compte, part du module Courses : refuse si une course est en
 * cours, annule celles en attente, puis efface les adresses des courses gardées
 * en comptabilité (positions arrondies à 0,01°, environ 1 km).
 */
@Injectable()
export class CoursesAccountDeletion
  implements AccountDeletionStep, OnModuleInit
{
  constructor(
    @Inject(PG_POOL) private readonly pool: pg.Pool,
    @Inject(AccountDeletion) private readonly deletion: AccountDeletion,
  ) {}

  onModuleInit(): void {
    this.deletion.register(this);
  }

  async blocker(userId: string): Promise<DeletionBlocker | null> {
    const { rowCount } = await this.pool.query(
      `SELECT 1 FROM courses.courses
        WHERE client_id = $1 AND status = ANY($2::text[]) LIMIT 1`,
      [userId, BLOCKING],
    );
    return rowCount
      ? {
          error: 'COURSE_EN_COURS',
          message:
            'Une course est en cours. Vous pourrez supprimer votre compte une fois la livraison terminée.',
        }
      : null;
  }

  async erase(userId: string): Promise<void> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const cancelled = await client.query<{ id: string }>(
        `UPDATE courses.courses
            SET status = 'CANCELLED', cancel_reason = 'Compte supprimé', updated_at = now()
          WHERE client_id = $1 AND status = ANY($2::text[])
          RETURNING id`,
        [userId, WAITING],
      );
      for (const { id } of cancelled.rows) {
        await client.query(
          `INSERT INTO courses.status_history (course_id, status, actor, note)
           VALUES ($1, 'CANCELLED', 'system', 'Compte supprimé')`,
          [id],
        );
      }
      await client.query(
        'DELETE FROM courses.goods_photos WHERE owner_id = $1',
        [userId],
      );
      // Demandes de devis : rien d'engagé, tout est effacé (photos comprises).
      await client.query(
        'DELETE FROM courses.quote_requests WHERE client_id = $1',
        [userId],
      );
      await client.query(
        `UPDATE courses.courses
            SET pickup_label = 'Adresse effacée', dropoff_name = 'Adresse effacée',
                dropoff_area = '', dropoff_landmark = '',
                pickup_lat = round(pickup_lat::numeric, 2),
                pickup_lng = round(pickup_lng::numeric, 2),
                dropoff_lat = round(dropoff_lat::numeric, 2),
                dropoff_lng = round(dropoff_lng::numeric, 2),
                updated_at = now()
          WHERE client_id = $1`,
        [userId],
      );
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }
}

import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';

export type PhotoType = 'image/jpeg' | 'image/png' | 'image/webp';

/** Photos de la marchandise (schéma « courses »). */
@Injectable()
export class PhotosRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /**
   * Enregistre une photo pas encore rattachée. Les photos jamais commandées
   * de plus d'un jour sont effacées au passage.
   */
  async add(
    ownerId: string,
    contentType: PhotoType,
    bytes: Buffer,
  ): Promise<string> {
    await this.pool.query(
      `DELETE FROM courses.goods_photos
        WHERE owner_id = $1 AND course_id IS NULL AND quote_request_id IS NULL
          AND created_at < now() - interval '1 day'`,
      [ownerId],
    );
    const { rows } = await this.pool.query<{ id: string }>(
      `INSERT INTO courses.goods_photos (owner_id, content_type, bytes)
       VALUES ($1, $2, $3) RETURNING id`,
      [ownerId, contentType, bytes],
    );
    return rows[0].id;
  }

  /** Photos en attente de commande envoyées ces dernières 24 h. */
  async countPending(ownerId: string): Promise<number> {
    const { rows } = await this.pool.query<{ n: string }>(
      `SELECT count(*) AS n FROM courses.goods_photos
        WHERE owner_id = $1 AND course_id IS NULL AND quote_request_id IS NULL`,
      [ownerId],
    );
    return Number(rows[0].n);
  }

  /** Combien de ces photos sont au client et encore libres. */
  async countAttachable(ownerId: string, ids: string[]): Promise<number> {
    const { rows } = await this.pool.query<{ n: string }>(
      `SELECT count(*) AS n FROM courses.goods_photos
        WHERE id = ANY($1::uuid[]) AND owner_id = $2 AND course_id IS NULL
          AND quote_request_id IS NULL`,
      [ids, ownerId],
    );
    return Number(rows[0].n);
  }

  async find(
    id: string,
    ownerId: string,
  ): Promise<{ content_type: PhotoType; bytes: Buffer } | null> {
    const { rows } = await this.pool.query<{
      content_type: PhotoType;
      bytes: Buffer;
    }>(
      `SELECT content_type, bytes FROM courses.goods_photos
        WHERE id = $1 AND owner_id = $2`,
      [id, ownerId],
    );
    return rows[0] ?? null;
  }
}

import { Inject, Injectable, OnModuleInit } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';
import {
  AccountDeletion,
  type AccountDeletionStep,
} from '../identity/index.js';

/**
 * Suppression de compte, part du module Tarification : les demandes et devis
 * jamais commandés sont effacés ; ceux d'une commande gardent leurs montants,
 * positions arrondies à 0,01° (environ 1 km). Les adresses enregistrées sont
 * effacées.
 */
@Injectable()
export class PricingAccountDeletion
  implements AccountDeletionStep, OnModuleInit
{
  constructor(
    @Inject(PG_POOL) private readonly pool: pg.Pool,
    @Inject(AccountDeletion) private readonly deletion: AccountDeletion,
  ) {}

  onModuleInit(): void {
    this.deletion.register(this);
  }

  blocker(): Promise<null> {
    return Promise.resolve(null);
  }

  async erase(userId: string): Promise<void> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      for (const table of ['pricing.offer_requests', 'pricing.quotes']) {
        await client.query(
          `DELETE FROM ${table} WHERE user_id = $1 AND used_at IS NULL`,
          [userId],
        );
        await client.query(
          `UPDATE ${table}
              SET from_lat = round(from_lat::numeric, 2),
                  from_lng = round(from_lng::numeric, 2),
                  to_lat = round(to_lat::numeric, 2),
                  to_lng = round(to_lng::numeric, 2)
            WHERE user_id = $1`,
          [userId],
        );
      }
      // Adresses enregistrées : rien de comptable, tout est effacé.
      await client.query(
        'DELETE FROM pricing.saved_places WHERE user_id = $1',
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

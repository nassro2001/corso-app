import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';
import type { Role } from './tokens.js';

export interface UserRow {
  id: string;
  phone: string | null;
  email: string | null;
  role: Role;
  status: 'active' | 'suspended' | 'deleted';
  created_at: Date;
  /** Le client a renseigné son profil. */
  has_profile: boolean;
}

export type CustomerType = 'INDIVIDUAL' | 'BUSINESS';

export interface ProfileRow {
  first_name: string;
  last_name: string;
  type: CustomerType;
  company_name: string | null;
  updated_at: Date;
}

const USER_COLUMNS = `u.id, u.phone, u.email, u.role, u.status, u.created_at,
  EXISTS (SELECT 1 FROM identity.customer_profiles p WHERE p.user_id = u.id) AS has_profile`;

export interface OtpRow {
  id: string;
  code_hash: string;
  attempts: number;
}

export interface SessionRow {
  id: string;
  user_id: string;
  role: Role;
  status: 'active' | 'suspended' | 'deleted';
}

/** Accès SQL du module (schéma « identity » uniquement). */
@Injectable()
export class IdentityRepository {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  // --- Codes de connexion -------------------------------------------------

  async countRecentChallenges(
    destination: string,
    seconds: number,
  ): Promise<number> {
    const { rows } = await this.pool.query<{ n: string }>(
      `SELECT count(*) AS n FROM identity.otp_challenges
        WHERE destination = $1 AND created_at > now() - make_interval(secs => $2)`,
      [destination, seconds],
    );
    return Number(rows[0].n);
  }

  /** Un nouveau code annule les précédents encore valides. */
  async createChallenge(input: {
    channel: 'sms' | 'email';
    destination: string;
    codeHash: string;
    ttlSeconds: number;
    ip: string | null;
  }): Promise<void> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      await client.query(
        `UPDATE identity.otp_challenges SET consumed_at = now()
          WHERE destination = $1 AND consumed_at IS NULL`,
        [input.destination],
      );
      await client.query(
        `INSERT INTO identity.otp_challenges
           (channel, destination, code_hash, expires_at, ip)
         VALUES ($1, $2, $3, now() + make_interval(secs => $4), $5)`,
        [
          input.channel,
          input.destination,
          input.codeHash,
          input.ttlSeconds,
          input.ip,
        ],
      );
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  /** Dernier code non utilisé et non expiré, verrouillé pour la vérification. */
  async activeChallenge(
    client: pg.PoolClient,
    destination: string,
  ): Promise<OtpRow | null> {
    const { rows } = await client.query<OtpRow>(
      `SELECT id, code_hash, attempts FROM identity.otp_challenges
        WHERE destination = $1 AND consumed_at IS NULL AND expires_at > now()
        ORDER BY created_at DESC LIMIT 1
        FOR UPDATE`,
      [destination],
    );
    return rows[0] ?? null;
  }

  async recordFailedAttempt(
    client: pg.PoolClient,
    id: string,
    maxAttempts: number,
  ): Promise<number> {
    const { rows } = await client.query<{ attempts: number }>(
      `UPDATE identity.otp_challenges
          SET attempts = attempts + 1,
              consumed_at = CASE WHEN attempts + 1 >= $2 THEN now() END
        WHERE id = $1 RETURNING attempts`,
      [id, maxAttempts],
    );
    return rows[0].attempts;
  }

  async consumeChallenge(client: pg.PoolClient, id: string): Promise<void> {
    await client.query(
      'UPDATE identity.otp_challenges SET consumed_at = now() WHERE id = $1',
      [id],
    );
  }

  // --- Comptes ------------------------------------------------------------

  /** Trouve le compte ou le crée ; `created` vaut true pour un nouveau compte. */
  async findOrCreateUser(
    client: pg.PoolClient,
    contact: { phone?: string; email?: string },
  ): Promise<{ user: UserRow; created: boolean }> {
    const column = contact.phone ? 'phone' : 'email';
    const value = contact.phone ?? contact.email;
    const inserted = await client.query<UserRow>(
      `INSERT INTO identity.users (${column}) VALUES ($1)
       ON CONFLICT (${column}) DO NOTHING
       RETURNING id, phone, email, role, status, created_at, false AS has_profile`,
      [value],
    );
    if (inserted.rows[0]) return { user: inserted.rows[0], created: true };
    const { rows } = await client.query<UserRow>(
      `SELECT ${USER_COLUMNS} FROM identity.users u WHERE u.${column} = $1`,
      [value],
    );
    return { user: rows[0], created: false };
  }

  async findUser(id: string): Promise<UserRow | null> {
    const { rows } = await this.pool.query<UserRow>(
      `SELECT ${USER_COLUMNS} FROM identity.users u WHERE u.id = $1`,
      [id],
    );
    return rows[0] ?? null;
  }

  // --- Profil client --------------------------------------------------------

  async findProfile(userId: string): Promise<ProfileRow | null> {
    const { rows } = await this.pool.query<ProfileRow>(
      `SELECT first_name, last_name, type, company_name, updated_at
         FROM identity.customer_profiles WHERE user_id = $1`,
      [userId],
    );
    return rows[0] ?? null;
  }

  /** Crée ou remplace le profil du client. */
  async saveProfile(
    userId: string,
    profile: {
      firstName: string;
      lastName: string;
      type: CustomerType;
      companyName: string | null;
    },
  ): Promise<ProfileRow> {
    const { rows } = await this.pool.query<ProfileRow>(
      `INSERT INTO identity.customer_profiles
         (user_id, first_name, last_name, type, company_name)
       VALUES ($1, $2, $3, $4, $5)
       ON CONFLICT (user_id) DO UPDATE
         SET first_name = EXCLUDED.first_name,
             last_name = EXCLUDED.last_name,
             type = EXCLUDED.type,
             company_name = EXCLUDED.company_name,
             updated_at = now()
       RETURNING first_name, last_name, type, company_name, updated_at`,
      [
        userId,
        profile.firstName,
        profile.lastName,
        profile.type,
        profile.companyName,
      ],
    );
    return rows[0];
  }

  /**
   * Efface le compte : profil, codes, sessions, numéro et e-mail. La ligne
   * reste (statut « deleted ») pour les courses gardées en comptabilité.
   */
  async eraseUser(userId: string): Promise<void> {
    await this.transaction(async (tx) => {
      await tx.query(
        `DELETE FROM identity.otp_challenges c USING identity.users u
          WHERE u.id = $1 AND c.destination IN (u.phone, u.email)`,
        [userId],
      );
      await tx.query(
        'DELETE FROM identity.customer_profiles WHERE user_id = $1',
        [userId],
      );
      await tx.query(
        `UPDATE identity.sessions
            SET revoked_at = now(), revoked_reason = 'account_deleted'
          WHERE user_id = $1 AND revoked_at IS NULL`,
        [userId],
      );
      await tx.query(
        `UPDATE identity.users
            SET phone = NULL, email = NULL, status = 'deleted', deleted_at = now()
          WHERE id = $1`,
        [userId],
      );
    });
  }

  async touchLogin(client: pg.PoolClient, userId: string): Promise<void> {
    await client.query(
      'UPDATE identity.users SET last_login_at = now() WHERE id = $1',
      [userId],
    );
  }

  // --- Sessions -------------------------------------------------------------

  async createSession(
    client: pg.PoolClient,
    input: {
      userId: string;
      refreshHash: string;
      ttlDays: number;
      deviceName: string | null;
      userAgent: string | null;
      ip: string | null;
    },
  ): Promise<string> {
    const { rows } = await client.query<{ id: string }>(
      `INSERT INTO identity.sessions
         (user_id, refresh_hash, expires_at, device_name, user_agent, ip)
       VALUES ($1, $2, now() + make_interval(days => $3), $4, $5, $6)
       RETURNING id`,
      [
        input.userId,
        input.refreshHash,
        input.ttlDays,
        input.deviceName,
        input.userAgent,
        input.ip,
      ],
    );
    return rows[0].id;
  }

  async revokeOtherSessions(
    client: pg.PoolClient,
    userId: string,
    keepSessionId: string,
  ): Promise<void> {
    await client.query(
      `UPDATE identity.sessions SET revoked_at = now(), revoked_reason = 'single_device'
        WHERE user_id = $1 AND id <> $2 AND revoked_at IS NULL`,
      [userId, keepSessionId],
    );
  }

  /**
   * Remplace le jeton de renouvellement (rotation) et prolonge la session.
   * Renvoie la session, ou `{ reused }` si c'est un ANCIEN jeton : signe de
   * vol, la session est alors révoquée.
   */
  async rotateSession(input: {
    oldHash: string;
    newHash: string;
    ttlDays: number;
  }): Promise<SessionRow | { reused: true } | null> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query<SessionRow>(
        `UPDATE identity.sessions s
            SET previous_refresh_hash = s.refresh_hash,
                refresh_hash = $2,
                last_used_at = now(),
                expires_at = now() + make_interval(days => $3)
           FROM identity.users u
          WHERE s.refresh_hash = $1 AND s.user_id = u.id
            AND s.revoked_at IS NULL AND s.expires_at > now()
          RETURNING s.id, s.user_id, u.role, u.status`,
        [input.oldHash, input.newHash, input.ttlDays],
      );
      if (rows[0]) {
        await client.query('COMMIT');
        return rows[0];
      }
      const reused = await client.query(
        `UPDATE identity.sessions
            SET revoked_at = now(), revoked_reason = 'refresh_token_reuse'
          WHERE previous_refresh_hash = $1 AND revoked_at IS NULL
          RETURNING id`,
        [input.oldHash],
      );
      await client.query('COMMIT');
      return reused.rowCount ? { reused: true } : null;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  /** La session existe, n'est ni révoquée ni expirée, et le compte est actif. */
  async isSessionActive(sessionId: string, userId: string): Promise<boolean> {
    const { rowCount } = await this.pool.query(
      `SELECT 1 FROM identity.sessions s
         JOIN identity.users u ON u.id = s.user_id
        WHERE s.id = $1 AND s.user_id = $2 AND s.revoked_at IS NULL
          AND s.expires_at > now() AND u.status = 'active'`,
      [sessionId, userId],
    );
    return rowCount === 1;
  }

  async revokeSession(sessionId: string, reason: string): Promise<void> {
    await this.pool.query(
      `UPDATE identity.sessions SET revoked_at = now(), revoked_reason = $2
        WHERE id = $1 AND revoked_at IS NULL`,
      [sessionId, reason],
    );
  }

  async transaction<T>(
    work: (client: pg.PoolClient) => Promise<T>,
  ): Promise<T> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const result = await work(client);
      await client.query('COMMIT');
      return result;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }
}

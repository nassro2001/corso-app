import { createHash, randomBytes } from 'node:crypto';
import {
  importPKCS8,
  importSPKI,
  jwtVerify,
  SignJWT,
  type CryptoKey,
} from 'jose';
import type { IdentityConfig } from './identity.config.js';

export type Role = 'client' | 'carrier' | 'operator' | 'admin';

/** Ce que contient un jeton d'accès vérifié. */
export interface AccessClaims {
  userId: string;
  role: Role;
  sessionId: string;
}

const ALG = 'ES256';

/** Jetons d'accès : JWT signés ES256, valables 15 minutes. */
export class AccessTokens {
  private constructor(
    private readonly privateKey: CryptoKey,
    private readonly publicKey: CryptoKey,
    private readonly issuer: string,
    readonly ttlSeconds: number,
  ) {}

  static async create(config: IdentityConfig): Promise<AccessTokens> {
    return new AccessTokens(
      await importPKCS8(config.jwtPrivateKeyPem, ALG),
      await importSPKI(config.jwtPublicKeyPem, ALG),
      config.jwtIssuer,
      config.accessTokenTtlSeconds,
    );
  }

  sign(claims: AccessClaims): Promise<string> {
    return new SignJWT({ role: claims.role, sid: claims.sessionId })
      .setProtectedHeader({ alg: ALG, typ: 'JWT' })
      .setSubject(claims.userId)
      .setIssuer(this.issuer)
      .setAudience('corso-api')
      .setIssuedAt()
      .setExpirationTime(`${this.ttlSeconds}s`)
      .sign(this.privateKey);
  }

  /** Renvoie null si le jeton est absent, falsifié, expiré ou mal formé. */
  async verify(token: string): Promise<AccessClaims | null> {
    try {
      const { payload } = await jwtVerify(token, this.publicKey, {
        issuer: this.issuer,
        audience: 'corso-api',
        algorithms: [ALG],
      });
      const { sub, role, sid } = payload;
      if (typeof sub !== 'string' || typeof sid !== 'string') return null;
      if (!['client', 'carrier', 'operator', 'admin'].includes(String(role))) {
        return null;
      }
      return { userId: sub, role: role as Role, sessionId: sid };
    } catch {
      return null;
    }
  }
}

/** Jeton de renouvellement : 256 bits aléatoires, opaque. */
export function newRefreshToken(): string {
  return randomBytes(32).toString('base64url');
}

/** Seule l'empreinte SHA-256 du jeton est stockée en base. */
export function hashRefreshToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

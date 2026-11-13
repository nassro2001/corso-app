import {
  BadRequestException,
  HttpException,
  HttpStatus,
  Inject,
  Injectable,
  Logger,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { IDENTITY_CONFIG, type IdentityConfig } from './identity.config.js';
import { IdentityRepository, type UserRow } from './identity.repository.js';
import {
  EMAIL_SENDER,
  SMS_SENDER,
  otpMessage,
  type MessageSender,
} from './messaging/senders.js';
import {
  maskDestination,
  normalizeEmail,
  normalizeIvorianMobile,
} from './contact.js';
import { generateOtpCode, hashOtpCode, otpMatches } from './otp.js';
import {
  AccessTokens,
  hashRefreshToken,
  newRefreshToken,
  type Role,
} from './tokens.js';

export type Channel = 'sms' | 'email';

export interface ClientInfo {
  ip: string | null;
  userAgent: string | null;
  deviceName?: string | null;
}

export interface SessionTokens {
  accessToken: string;
  accessTokenExpiresIn: number;
  refreshToken: string;
  tokenType: 'Bearer';
}

/** Erreur 429 avec le délai à attendre (en-tête Retry-After). */
export class TooManyRequests extends HttpException {
  constructor(readonly retryAfterSeconds: number) {
    super(
      {
        error: 'TROP_DE_DEMANDES',
        message: `Trop de demandes. Réessayez dans ${retryAfterSeconds} s.`,
        retryAfter: retryAfterSeconds,
      },
      HttpStatus.TOO_MANY_REQUESTS,
    );
  }
}

@Injectable()
export class AuthService {
  private readonly logger = new Logger('Auth');

  constructor(
    @Inject(IDENTITY_CONFIG) private readonly config: IdentityConfig,
    @Inject(IdentityRepository) private readonly repo: IdentityRepository,
    @Inject(AccessTokens) private readonly tokens: AccessTokens,
    @Inject(SMS_SENDER) private readonly sms: MessageSender,
    @Inject(EMAIL_SENDER) private readonly email: MessageSender,
  ) {}

  private destinationFor(channel: Channel, raw: string): string {
    const destination =
      channel === 'sms' ? normalizeIvorianMobile(raw) : normalizeEmail(raw);
    if (!destination) {
      throw new BadRequestException({
        error: 'DESTINATION_INVALIDE',
        message:
          channel === 'sms'
            ? 'Numéro invalide : un mobile ivoirien commence par 01, 05 ou 07.'
            : 'Adresse e-mail invalide.',
      });
    }
    return destination;
  }

  /**
   * Envoie un code. En connexion (`purpose: 'login'`), le compte doit exister :
   * sinon 404 COMPTE_INTROUVABLE et aucun SMS n'est payé. Les limites par
   * adresse IP freinent qui voudrait tester des numéros en masse.
   */
  async requestCode(
    channel: Channel,
    rawDestination: string,
    client: ClientInfo,
    purpose?: 'login' | 'signup',
  ): Promise<{ expiresIn: number; resendIn: number }> {
    const destination = this.destinationFor(channel, rawDestination);
    const c = this.config;

    if (
      purpose === 'login' &&
      !(await this.repo.userExists(
        channel === 'sms' ? { phone: destination } : { email: destination },
      ))
    ) {
      throw new NotFoundException({
        error: 'COMPTE_INTROUVABLE',
        message:
          channel === 'sms'
            ? 'Aucun compte CORSO avec ce numéro. Créez un compte pour commencer.'
            : 'Aucun compte CORSO avec cette adresse. Créez un compte pour commencer.',
      });
    }

    if (
      await this.repo.countRecentChallenges(destination, c.otpResendSeconds)
    ) {
      throw new TooManyRequests(c.otpResendSeconds);
    }
    if (
      (await this.repo.countRecentChallenges(destination, 3600)) >=
      c.otpMaxPerHour
    ) {
      throw new TooManyRequests(3600);
    }

    const code = generateOtpCode();
    await this.repo.createChallenge({
      channel,
      destination,
      codeHash: hashOtpCode(c.otpPepper, destination, code),
      ttlSeconds: c.otpTtlSeconds,
      ip: client.ip,
    });
    await (channel === 'sms' ? this.sms : this.email).send(
      destination,
      otpMessage(code),
    );
    this.logger.log(`Code envoyé à ${maskDestination(destination)}`);
    return { expiresIn: c.otpTtlSeconds, resendIn: c.otpResendSeconds };
  }

  /** Vérifie le code ; crée le compte au premier passage et ouvre une session. */
  async verifyCode(
    channel: Channel,
    rawDestination: string,
    code: string,
    client: ClientInfo,
  ): Promise<SessionTokens & { isNewUser: boolean; user: PublicUser }> {
    const destination = this.destinationFor(channel, rawDestination);
    const c = this.config;
    const refreshToken = newRefreshToken();

    const outcome = await this.repo.transaction(async (tx) => {
      const challenge = await this.repo.activeChallenge(tx, destination);
      if (!challenge) return { ok: false as const, attemptsLeft: 0 };

      const given = hashOtpCode(c.otpPepper, destination, code);
      if (!otpMatches(challenge.code_hash, given)) {
        const attempts = await this.repo.recordFailedAttempt(
          tx,
          challenge.id,
          c.otpMaxAttempts,
        );
        return {
          ok: false as const,
          attemptsLeft: Math.max(0, c.otpMaxAttempts - attempts),
        };
      }

      await this.repo.consumeChallenge(tx, challenge.id);
      const { user, created } = await this.repo.findOrCreateUser(
        tx,
        channel === 'sms' ? { phone: destination } : { email: destination },
      );
      if (user.status !== 'active')
        return { ok: false as const, suspended: true };

      await this.repo.touchLogin(tx, user.id);
      const sessionId = await this.repo.createSession(tx, {
        userId: user.id,
        refreshHash: hashRefreshToken(refreshToken),
        ttlDays: c.sessionTtlDays,
        deviceName: client.deviceName ?? null,
        userAgent: client.userAgent,
        ip: client.ip,
      });
      // Transporteurs : un seul appareil connecté à la fois.
      if (user.role === 'carrier') {
        await this.repo.revokeOtherSessions(tx, user.id, sessionId);
      }
      return { ok: true as const, user, created, sessionId };
    });

    if (!outcome.ok) {
      if ('suspended' in outcome) {
        throw new UnauthorizedException({
          error: 'COMPTE_SUSPENDU',
          message: 'Ce compte est suspendu. Contactez le support CORSO.',
        });
      }
      throw new BadRequestException({
        error: 'CODE_INVALIDE',
        message:
          outcome.attemptsLeft > 0
            ? 'Code incorrect ou expiré.'
            : "Code expiré ou trop d'essais : demandez un nouveau code.",
        attemptsLeft: outcome.attemptsLeft,
      });
    }

    this.logger.log(
      `Connexion de ${maskDestination(destination)}${outcome.created ? ' (nouveau compte)' : ''}`,
    );
    return {
      ...(await this.issue(
        outcome.user.id,
        outcome.user.role,
        outcome.sessionId,
      )),
      refreshToken,
      isNewUser: outcome.created,
      user: toPublicUser(outcome.user),
    };
  }

  /** Échange un jeton de renouvellement contre une nouvelle paire (rotation). */
  async refresh(refreshToken: string): Promise<SessionTokens> {
    const next = newRefreshToken();
    const result = await this.repo.rotateSession({
      oldHash: hashRefreshToken(refreshToken),
      newHash: hashRefreshToken(next),
      ttlDays: this.config.sessionTtlDays,
    });
    if (!result || 'reused' in result || result.status !== 'active') {
      if (result && 'reused' in result) {
        this.logger.warn(
          'Jeton de renouvellement réutilisé : session révoquée',
        );
      }
      throw new UnauthorizedException({
        error: 'SESSION_INVALIDE',
        message: 'Session expirée. Reconnectez-vous.',
      });
    }
    return {
      ...(await this.issue(result.user_id, result.role, result.id)),
      refreshToken: next,
    };
  }

  async logout(sessionId: string): Promise<void> {
    await this.repo.revokeSession(sessionId, 'logout');
  }

  async me(userId: string): Promise<PublicUser> {
    const user = await this.repo.findUser(userId);
    if (!user) throw new UnauthorizedException();
    return toPublicUser(user);
  }

  private async issue(
    userId: string,
    role: Role,
    sessionId: string,
  ): Promise<Omit<SessionTokens, 'refreshToken'>> {
    return {
      accessToken: await this.tokens.sign({ userId, role, sessionId }),
      accessTokenExpiresIn: this.tokens.ttlSeconds,
      tokenType: 'Bearer',
    };
  }
}

export interface PublicUser {
  id: string;
  phone: string | null;
  email: string | null;
  role: Role;
  createdAt: string;
  profileComplete: boolean;
}

function toPublicUser(user: UserRow): PublicUser {
  return {
    id: user.id,
    phone: user.phone,
    email: user.email,
    role: user.role,
    createdAt: user.created_at.toISOString(),
    profileComplete: user.has_profile,
  };
}

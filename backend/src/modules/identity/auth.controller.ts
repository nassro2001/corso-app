import {
  ArgumentsHost,
  Body,
  Catch,
  Controller,
  ExceptionFilter,
  Get,
  HttpCode,
  Inject,
  Post,
  Req,
  UseFilters,
} from '@nestjs/common';
import {
  ApiAcceptedResponse,
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiBody,
  ApiNoContentResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import type { Request, Response } from 'express';
import {
  AuthService,
  TooManyRequests,
  type ClientInfo,
} from './auth.service.js';
import { Public } from '../../shared/security/public.decorator.js';
import { CurrentUser } from './auth.guard.js';
import {
  ErrorResponse,
  parseBody,
  RefreshBody,
  refreshSchema,
  RequestCodeBodyWithPurpose,
  RequestCodeResponse,
  requestCodeSchema,
  TokensResponse,
  UserResponse,
  VerifyCodeBody,
  VerifyCodeResponse,
  verifyCodeSchema,
} from './auth.dto.js';
import { IpRateLimiter } from './ip-rate-limiter.js';
import type { AccessClaims } from './tokens.js';

/** Ajoute l'en-tête standard Retry-After aux réponses 429. */
@Catch(TooManyRequests)
class RetryAfterFilter implements ExceptionFilter {
  catch(exception: TooManyRequests, host: ArgumentsHost): void {
    host
      .switchToHttp()
      .getResponse<Response>()
      .status(429)
      .setHeader('Retry-After', String(exception.retryAfterSeconds))
      .json({ statusCode: 429, ...(exception.getResponse() as object) });
  }
}

function clientInfo(req: Request, deviceName?: string): ClientInfo {
  return {
    ip: req.ip ?? null,
    userAgent: req.headers['user-agent']?.slice(0, 300) ?? null,
    deviceName: deviceName ?? null,
  };
}

@ApiTags('Connexion')
@Controller()
@UseFilters(RetryAfterFilter)
export class AuthController {
  // Par adresse IP : 10 demandes de code et 30 vérifications par 15 min.
  private readonly requestLimiter = new IpRateLimiter(10, 15 * 60_000);
  private readonly verifyLimiter = new IpRateLimiter(30, 15 * 60_000);

  constructor(@Inject(AuthService) private readonly auth: AuthService) {}

  @Public()
  @Post('auth/otp/demande')
  @HttpCode(202)
  @ApiOperation({
    summary: 'Envoyer un code de connexion',
    description:
      'Envoie un code à 6 chiffres par SMS (Orange) ou par e-mail, valable 10 min. ' +
      "Avec purpose = login (« J'ai déjà un compte »), le compte doit exister : sinon 404 COMPTE_INTROUVABLE, sans envoi. " +
      'Limites : 1 code toutes les 30 s et 5 par heure pour une même destination, 10 demandes par 15 min par adresse IP.',
  })
  @ApiBody({ type: RequestCodeBodyWithPurpose })
  @ApiAcceptedResponse({
    type: RequestCodeResponse,
    description: 'Code envoyé.',
  })
  @ApiBadRequestResponse({
    type: ErrorResponse,
    description: 'DESTINATION_INVALIDE ou REQUETE_INVALIDE.',
  })
  @ApiNotFoundResponse({
    type: ErrorResponse,
    description: 'COMPTE_INTROUVABLE (purpose = login uniquement).',
  })
  @ApiTooManyRequestsResponse({
    type: ErrorResponse,
    description: 'TROP_DE_DEMANDES (voir Retry-After).',
  })
  requestCode(@Body() body: unknown, @Req() req: Request) {
    this.requestLimiter.check(req.ip ?? null);
    const input = parseBody(requestCodeSchema, body);
    return this.auth.requestCode(
      input.channel,
      input.destination,
      clientInfo(req),
      input.purpose,
    );
  }

  @Public()
  @Post('auth/otp/verification')
  @HttpCode(200)
  @ApiOperation({
    summary: 'Vérifier le code et ouvrir une session',
    description:
      'Crée le compte au premier passage (isNewUser = true). ' +
      'Un code est à usage unique ; après 5 erreurs, il faut en redemander un.',
  })
  @ApiBody({ type: VerifyCodeBody })
  @ApiOkResponse({ type: VerifyCodeResponse, description: 'Connecté.' })
  @ApiBadRequestResponse({
    type: ErrorResponse,
    description:
      'CODE_INVALIDE (avec attemptsLeft), DESTINATION_INVALIDE ou REQUETE_INVALIDE.',
  })
  @ApiUnauthorizedResponse({
    type: ErrorResponse,
    description: 'COMPTE_SUSPENDU.',
  })
  @ApiTooManyRequestsResponse({ type: ErrorResponse })
  verifyCode(@Body() body: unknown, @Req() req: Request) {
    this.verifyLimiter.check(req.ip ?? null);
    const input = parseBody(verifyCodeSchema, body);
    return this.auth.verifyCode(
      input.channel,
      input.destination,
      input.code,
      clientInfo(req, input.deviceName),
    );
  }

  @Public()
  @Post('auth/renouveler')
  @HttpCode(200)
  @ApiOperation({
    summary: 'Renouveler les jetons',
    description:
      "Échange le jeton de renouvellement contre une nouvelle paire. L'ancien jeton devient inutilisable ; " +
      "s'il est présenté de nouveau (vol probable), toute la session est révoquée.",
  })
  @ApiBody({ type: RefreshBody })
  @ApiOkResponse({ type: TokensResponse })
  @ApiUnauthorizedResponse({
    type: ErrorResponse,
    description: 'SESSION_INVALIDE : il faut se reconnecter.',
  })
  refresh(@Body() body: unknown) {
    return this.auth.refresh(parseBody(refreshSchema, body).refreshToken);
  }

  @Post('auth/deconnexion')
  @HttpCode(204)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Se déconnecter',
    description: 'Révoque la session de cet appareil côté serveur.',
  })
  @ApiNoContentResponse({ description: 'Déconnecté.' })
  @ApiUnauthorizedResponse({ type: ErrorResponse })
  async logout(@CurrentUser() user: AccessClaims): Promise<void> {
    await this.auth.logout(user.sessionId);
  }

  @Get('moi')
  @ApiBearerAuth()
  @ApiTags('Compte')
  @ApiOperation({ summary: 'Mon compte' })
  @ApiOkResponse({ type: UserResponse })
  @ApiUnauthorizedResponse({
    type: ErrorResponse,
    description: 'NON_AUTHENTIFIE.',
  })
  me(@CurrentUser() user: AccessClaims) {
    return this.auth.me(user.userId);
  }
}

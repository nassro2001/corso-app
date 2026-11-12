import {
  CanActivate,
  createParamDecorator,
  ExecutionContext,
  Inject,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import type { Request } from 'express';
import { IS_PUBLIC } from '../../shared/security/public.decorator.js';
import { IdentityRepository } from './identity.repository.js';
import { AccessTokens, type AccessClaims } from './tokens.js';

/** Utilisateur connecté, injecté dans un paramètre de contrôleur. */
export const CurrentUser = createParamDecorator(
  (_: unknown, ctx: ExecutionContext): AccessClaims =>
    ctx.switchToHttp().getRequest<Request & { user: AccessClaims }>().user,
);

/**
 * Garde globale : chaque requête doit porter « Authorization: Bearer <jeton> »
 * valide ET une session encore active en base (une déconnexion ou une
 * suspension prend effet immédiatement, sans attendre l'expiration du jeton).
 */
@Injectable()
export class AuthGuard implements CanActivate {
  constructor(
    @Inject(Reflector) private readonly reflector: Reflector,
    @Inject(AccessTokens) private readonly tokens: AccessTokens,
    @Inject(IdentityRepository) private readonly repo: IdentityRepository,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [
      context.getHandler(),
      context.getClass(),
    ]);
    if (isPublic) return true;

    const request = context
      .switchToHttp()
      .getRequest<Request & { user?: AccessClaims }>();
    const [scheme, token] = (request.headers.authorization ?? '').split(' ');
    const claims =
      scheme === 'Bearer' && token ? await this.tokens.verify(token) : null;
    if (
      !claims ||
      !(await this.repo.isSessionActive(claims.sessionId, claims.userId))
    ) {
      throw new UnauthorizedException({
        error: 'NON_AUTHENTIFIE',
        message: 'Connexion requise.',
      });
    }
    request.user = claims;
    return true;
  }
}

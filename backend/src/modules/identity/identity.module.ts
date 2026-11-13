import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { AuthController } from './auth.controller.js';
import { AuthGuard } from './auth.guard.js';
import { AuthService } from './auth.service.js';
import {
  IDENTITY_CONFIG,
  loadIdentityConfig,
  type IdentityConfig,
} from './identity.config.js';
import { IdentityRepository } from './identity.repository.js';
import {
  ConsoleSender,
  EMAIL_SENDER,
  OrangeSmsSender,
  SMS_SENDER,
} from './messaging/senders.js';
import { ProfileController } from './profile.controller.js';
import { AccessTokens } from './tokens.js';

// Comptes & identité : connexion par code SMS ou e-mail, sessions, rôles
// (client, transporteur, opérateur, administrateur).
@Module({
  controllers: [AuthController, ProfileController],
  providers: [
    { provide: IDENTITY_CONFIG, useFactory: loadIdentityConfig },
    {
      provide: AccessTokens,
      useFactory: (config: IdentityConfig) => AccessTokens.create(config),
      inject: [IDENTITY_CONFIG],
    },
    {
      provide: SMS_SENDER,
      useFactory: (config: IdentityConfig) =>
        config.sms.provider === 'orange'
          ? new OrangeSmsSender(config.sms)
          : new ConsoleSender('SMS'),
      inject: [IDENTITY_CONFIG],
    },
    // E-mail : fournisseur à brancher (en attendant : journaux du serveur).
    { provide: EMAIL_SENDER, useValue: new ConsoleSender('E-mail') },
    IdentityRepository,
    AuthService,
    // Toutes les routes de l'API exigent une session, sauf celles marquées @Public().
    { provide: APP_GUARD, useClass: AuthGuard },
  ],
  exports: [AccessTokens],
})
export class IdentityModule {}

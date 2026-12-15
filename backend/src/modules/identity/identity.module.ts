import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { AccountController } from './account.controller.js';
import { AccountDeletion } from './account-deletion.js';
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
import { SmtpEmailSender } from './messaging/smtp-email.js';
import { AccessTokens } from './tokens.js';

// Comptes & identité : connexion par code SMS ou e-mail, sessions, rôles
// (client, transporteur, opérateur, administrateur).
@Module({
  controllers: [AuthController, ProfileController, AccountController],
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
    {
      provide: EMAIL_SENDER,
      useFactory: (config: IdentityConfig) =>
        config.email.provider === 'smtp'
          ? new SmtpEmailSender(config.email)
          : new ConsoleSender('E-mail'),
      inject: [IDENTITY_CONFIG],
    },
    IdentityRepository,
    AccountDeletion,
    AuthService,
    // Toutes les routes de l'API exigent une session, sauf celles marquées @Public().
    { provide: APP_GUARD, useClass: AuthGuard },
  ],
  exports: [AccessTokens, AccountDeletion],
})
export class IdentityModule {}

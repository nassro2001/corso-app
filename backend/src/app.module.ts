import { Module } from '@nestjs/common';
import { SharedModule } from './shared/shared.module.js';
import { IdentityModule } from './modules/identity/index.js';
import { CarriersModule } from './modules/carriers/index.js';
import { CoursesModule } from './modules/courses/index.js';
import { PricingModule } from './modules/pricing/index.js';
import { MatchingModule } from './modules/matching/index.js';
import { PaymentsModule } from './modules/payments/index.js';
import { NotificationsModule } from './modules/notifications/index.js';
import { BackofficeModule } from './modules/backoffice/index.js';

@Module({
  imports: [
    SharedModule,
    IdentityModule,
    CarriersModule,
    CoursesModule,
    PricingModule,
    MatchingModule,
    PaymentsModule,
    NotificationsModule,
    BackofficeModule,
  ],
})
export class AppModule {}

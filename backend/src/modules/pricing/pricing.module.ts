import { Module } from '@nestjs/common';
import { PricingService } from './pricing.service.js';
import {
  InMemoryTariffRepository,
  TARIFF_REPOSITORY,
} from './tariff.repository.js';

// Tarification : formule de prix paramétrable par catégorie de véhicule.
@Module({
  providers: [
    PricingService,
    { provide: TARIFF_REPOSITORY, useClass: InMemoryTariffRepository },
  ],
  exports: [PricingService],
})
export class PricingModule {}

import { Module } from '@nestjs/common';
import { PricingService } from './pricing.service.js';
import {
  GooglePlacesProvider,
  NoPlacesProvider,
  PLACES_PROVIDER,
} from './places.js';
import { PlacesController } from './places.controller.js';
import { QuoteBook } from './quote-book.js';
import { QuoteController } from './quote.controller.js';
import {
  CachedRouteProvider,
  EstimatedRouteProvider,
  GoogleRoutesProvider,
  ROUTE_PROVIDER,
} from './routing.js';
import {
  InMemoryTariffRepository,
  TARIFF_REPOSITORY,
} from './tariff.repository.js';

// Tarification : formule de prix paramétrable par catégorie de véhicule,
// devis à prix fixe (itinéraire Google Routes si GOOGLE_MAPS_API_KEY est
// renseignée, sinon estimation locale).
@Module({
  controllers: [QuoteController, PlacesController],
  providers: [
    PricingService,
    QuoteBook,
    { provide: TARIFF_REPOSITORY, useClass: InMemoryTariffRepository },
    {
      provide: ROUTE_PROVIDER,
      useFactory: () => {
        const key = process.env.GOOGLE_MAPS_API_KEY;
        return new CachedRouteProvider(
          key ? new GoogleRoutesProvider(key) : new EstimatedRouteProvider(),
        );
      },
    },
    {
      provide: PLACES_PROVIDER,
      useFactory: () => {
        const key = process.env.GOOGLE_MAPS_API_KEY;
        return key ? new GooglePlacesProvider(key) : new NoPlacesProvider();
      },
    },
  ],
  exports: [PricingService, QuoteBook],
})
export class PricingModule {}

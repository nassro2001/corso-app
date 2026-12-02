import { Module } from '@nestjs/common';
import { CarriersModule } from '../carriers/index.js';
import { OfferBook } from './offer-book.js';
import { OffersController } from './offers.controller.js';
import {
  GooglePlacesProvider,
  NoPlacesProvider,
  PLACES_PROVIDER,
} from './places.js';
import { PlacesController } from './places.controller.js';
import {
  CachedRouteProvider,
  EstimatedRouteProvider,
  GoogleRoutesProvider,
  ROUTE_PROVIDER,
} from './routing.js';

// Offres : le prix de chaque transporteur, avec ses propres tarifs (itinéraire
// Google Routes si GOOGLE_MAPS_API_KEY est renseignée, sinon estimation
// locale), et recherche d'adresse.
@Module({
  imports: [CarriersModule],
  controllers: [OffersController, PlacesController],
  providers: [
    OfferBook,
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
  exports: [OfferBook],
})
export class PricingModule {}

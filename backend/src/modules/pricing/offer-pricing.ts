import type { AvailableCarrier } from '../carriers/index.js';
import type { VehicleCategory } from '../../shared/domain/vehicle-category.js';
import { haversineKm, MINUTES_PER_KM, ROAD_FACTOR } from './routing.js';
import type { LatLng } from './routing.js';

/** Réglages CORSO (table pricing.settings). */
export interface PricingSettings {
  commissionRate: number; // 0.1 = 10 %
  freeWaitingMinutes: number;
  roundingStep: number; // FCFA
}

export interface PricedOffer {
  carrierId: string;
  carrierName: string;
  shortName: string;
  rating: number | null;
  trips: number;
  vehicle: VehicleCategory;
  /** Temps estimé pour arriver au chargement. */
  pickupMinutes: number;
  transport: number;
  handling: number;
  waitingPer15Min: number;
  price: number;
  commission: number;
}

/** Au-delà, un transporteur est trop loin du chargement pour être proposé. */
export const MAX_PICKUP_KM = 50;

/** Au plus autant d'offres affichées. */
export const MAX_OFFERS = 20;

/**
 * Prix d'un transporteur, avec SES tarifs : base + km + manutention, arrondi
 * au palier supérieur. L'arrondi est compris dans le transport, pour que
 * transport + manutention = prix affiché.
 */
export function priceOffer(
  carrier: AvailableCarrier,
  request: { distanceKm: number; handlers: number; pickup: LatLng },
  settings: PricingSettings,
): PricedOffer {
  const handling = request.handlers * carrier.handlingPerPerson;
  const raw = carrier.baseFare + request.distanceKm * carrier.perKm + handling;
  const price = Math.max(
    settings.roundingStep,
    Math.ceil(raw / settings.roundingStep) * settings.roundingStep,
  );
  return {
    carrierId: carrier.carrierId,
    carrierName: carrier.displayName,
    shortName: carrier.shortName,
    rating: carrier.rating,
    trips: carrier.trips,
    vehicle: carrier.vehicle,
    pickupMinutes: Math.max(
      1,
      Math.round(
        haversineKm(carrier, request.pickup) * ROAD_FACTOR * MINUTES_PER_KM,
      ),
    ),
    transport: price - handling,
    handling,
    waitingPer15Min: carrier.waitingPer15Min,
    price,
    commission: Math.round(price * settings.commissionRate),
  };
}

/**
 * Les offres d'une demande : une seule par transporteur (son véhicule le
 * moins cher parmi ceux qui conviennent), de la moins chère à la plus chère.
 */
export function buildOffers(
  carriers: AvailableCarrier[],
  request: { distanceKm: number; handlers: number; pickup: LatLng },
  settings: PricingSettings,
): PricedOffer[] {
  const best = new Map<string, PricedOffer>();
  for (const carrier of carriers) {
    if (haversineKm(carrier, request.pickup) > MAX_PICKUP_KM) continue;
    const offer = priceOffer(carrier, request, settings);
    const current = best.get(offer.carrierId);
    if (!current || offer.price < current.price) {
      best.set(offer.carrierId, offer);
    }
  }
  return [...best.values()]
    .sort((a, b) => a.price - b.price || a.pickupMinutes - b.pickupMinutes)
    .slice(0, MAX_OFFERS);
}

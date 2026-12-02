import type { AvailableCarrier } from '../carriers/index.js';
import { VehicleCategory } from '../../shared/domain/vehicle-category.js';
import { buildOffers, priceOffer } from './offer-pricing.js';

const settings = {
  commissionRate: 0.1,
  freeWaitingMinutes: 30,
  roundingStep: 500,
};
const pickup = { lat: 5.2939, lng: -3.9862 };
const request = { distanceKm: 12.3, handlers: 2, pickup };

const carrier = (over: Partial<AvailableCarrier> = {}): AvailableCarrier => ({
  carrierId: 'c1',
  displayName: 'Koffi Yao',
  shortName: 'Koffi',
  rating: 4.8,
  trips: 312,
  ...pickup,
  vehicle: VehicleCategory.Truck3_5T,
  baseFare: 10000,
  perKm: 500,
  handlingPerPerson: 3000,
  waitingPer15Min: 1000,
  ...over,
});

describe('priceOffer', () => {
  it("uses the carrier's own tariff, rounds up, and takes 10 %", () => {
    const offer = priceOffer(carrier(), request, settings);
    // 10 000 + 12,3 × 500 + 2 × 3 000 = 22 150 → 22 500
    expect(offer.price).toBe(22500);
    expect(offer.handling).toBe(6000);
    expect(offer.transport + offer.handling).toBe(offer.price);
    expect(offer.commission).toBe(2250);
    expect(offer.pickupMinutes).toBe(1);
  });

  it('is never free', () => {
    const offer = priceOffer(
      carrier({ baseFare: 0, perKm: 0, handlingPerPerson: 0 }),
      request,
      settings,
    );
    expect(offer.price).toBe(500);
  });
});

describe('buildOffers', () => {
  it('keeps one offer per carrier (the cheapest), sorted by price', () => {
    const offers = buildOffers(
      [
        carrier({ vehicle: VehicleCategory.Truck5T, baseFare: 20000 }),
        carrier(),
        carrier({ carrierId: 'c2', baseFare: 5000 }),
      ],
      request,
      settings,
    );
    expect(offers.map((o) => [o.carrierId, o.vehicle])).toEqual([
      ['c2', VehicleCategory.Truck3_5T],
      ['c1', VehicleCategory.Truck3_5T],
    ]);
  });

  it('leaves out carriers too far from the pickup', () => {
    // Bouaké, à environ 270 km.
    const far = carrier({ lat: 7.69, lng: -5.03 });
    expect(buildOffers([far], request, settings)).toEqual([]);
  });
});

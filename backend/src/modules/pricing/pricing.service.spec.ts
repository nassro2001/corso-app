import { VehicleCategory } from '../../shared/domain/vehicle-category.js';
import { computeQuote, computeWaitingFee } from './pricing.service.js';
import type { PricingSettings, VehicleTariff } from './pricing.types.js';

const tariff: VehicleTariff = {
  category: VehicleCategory.Truck3_5T,
  baseFare: 10000,
  perKm: 500,
  handlingPerPerson: 3000,
  urgencySurcharge: 5000,
  waitingFeePer15Min: 1000,
};
const settings: PricingSettings = {
  commissionRate: 0.12,
  freeWaitingMinutes: 30,
  roundingStep: 500,
};

describe('computeQuote', () => {
  it('applies base, distance, handling and urgency, then rounds up to the step', () => {
    const quote = computeQuote(
      {
        category: VehicleCategory.Truck3_5T,
        distanceKm: 12.3,
        handlers: 2,
        urgent: true,
      },
      tariff,
      settings,
    );
    // 10000 + 12.3 × 500 + 2 × 3000 + 5000 = 27150 → 27500
    expect(quote.price).toBe(27500);
    expect(quote.commission).toBe(3300);
    expect(quote.carrierPayout).toBe(24200);
  });

  it('keeps an exact multiple of the step unchanged', () => {
    const quote = computeQuote(
      {
        category: VehicleCategory.Truck3_5T,
        distanceKm: 10,
        handlers: 0,
        urgent: false,
      },
      tariff,
      settings,
    );
    expect(quote.price).toBe(15000);
  });

  it('rejects a negative distance', () => {
    expect(() =>
      computeQuote(
        {
          category: VehicleCategory.Truck3_5T,
          distanceKm: -1,
          handlers: 0,
          urgent: false,
        },
        tariff,
        settings,
      ),
    ).toThrow();
  });
});

describe('computeWaitingFee', () => {
  it('is free within the free waiting time', () => {
    expect(computeWaitingFee(30, tariff, settings)).toBe(0);
  });

  it('charges each started 15-minute block after the free time', () => {
    expect(computeWaitingFee(31, tariff, settings)).toBe(1000);
    expect(computeWaitingFee(61, tariff, settings)).toBe(3000);
  });
});

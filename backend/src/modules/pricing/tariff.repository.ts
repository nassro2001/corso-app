import { Injectable } from '@nestjs/common';
import { VehicleCategory } from '../../shared/domain/vehicle-category.js';
import type { PricingSettings, VehicleTariff } from './pricing.types.js';

export const TARIFF_REPOSITORY = Symbol('TARIFF_REPOSITORY');

export interface TariffRepository {
  findTariff(category: VehicleCategory): Promise<VehicleTariff | undefined>;
  getSettings(): Promise<PricingSettings>;
}

// ATTENTION : valeurs d'exemple pour faire tourner le squelette.
// À remplacer par la grille fournie par le client (cadrage, section 11),
// stockée dans le schéma "pricing" et modifiable depuis le back-office.
const EXAMPLE_TARIFFS: VehicleTariff[] = [
  {
    category: VehicleCategory.Tricycle,
    baseFare: 1000,
    perKm: 100,
    handlingPerPerson: 1000,
    urgencySurcharge: 500,
    waitingFeePer15Min: 250,
  },
  {
    category: VehicleCategory.Pickup,
    baseFare: 2000,
    perKm: 200,
    handlingPerPerson: 1500,
    urgencySurcharge: 1000,
    waitingFeePer15Min: 500,
  },
];

@Injectable()
export class InMemoryTariffRepository implements TariffRepository {
  private readonly tariffs = new Map(
    EXAMPLE_TARIFFS.map((t) => [t.category, t]),
  );

  async findTariff(
    category: VehicleCategory,
  ): Promise<VehicleTariff | undefined> {
    return this.tariffs.get(category);
  }

  async getSettings(): Promise<PricingSettings> {
    return { commissionRate: 0.12, freeWaitingMinutes: 30, roundingStep: 500 };
  }
}

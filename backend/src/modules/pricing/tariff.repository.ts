import { Injectable } from '@nestjs/common';
import { VehicleCategory } from '../../shared/domain/vehicle-category.js';
import type { PricingSettings, VehicleTariff } from './pricing.types.js';

export const TARIFF_REPOSITORY = Symbol('TARIFF_REPOSITORY');

export interface TariffRepository {
  findTariff(category: VehicleCategory): Promise<VehicleTariff | undefined>;
  getSettings(): Promise<PricingSettings>;
}

// ATTENTION : grille d'exemple (la même que l'appli en démonstration :
// Zone 4 → Vridi, 14,2 km, 38 500 FCFA en camion 3,5 t).
// À remplacer par la grille fournie par le client (cadrage, section 11),
// stockée dans le schéma "pricing" et modifiable depuis le back-office.
const EXAMPLE_TARIFFS: VehicleTariff[] = [
  {
    category: VehicleCategory.Tricycle,
    baseFare: 3000,
    perKm: 450,
    handlingPerPerson: 3000,
    urgencySurcharge: 1000,
    waitingFeePer15Min: 250,
  },
  {
    category: VehicleCategory.Pickup,
    baseFare: 6000,
    perKm: 870,
    handlingPerPerson: 3000,
    urgencySurcharge: 2000,
    waitingFeePer15Min: 500,
  },
  {
    category: VehicleCategory.Van,
    baseFare: 8000,
    perKm: 1120,
    handlingPerPerson: 3000,
    urgencySurcharge: 2500,
    waitingFeePer15Min: 750,
  },
  {
    category: VehicleCategory.Truck3_5T,
    baseFare: 12000,
    perKm: 1860,
    handlingPerPerson: 3000,
    urgencySurcharge: 4000,
    waitingFeePer15Min: 1000,
  },
  {
    category: VehicleCategory.Truck5T,
    baseFare: 16000,
    perKm: 2520,
    handlingPerPerson: 3000,
    urgencySurcharge: 5000,
    waitingFeePer15Min: 1250,
  },
  {
    category: VehicleCategory.Truck10T,
    baseFare: 25000,
    perKm: 3790,
    handlingPerPerson: 3000,
    urgencySurcharge: 8000,
    waitingFeePer15Min: 2000,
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

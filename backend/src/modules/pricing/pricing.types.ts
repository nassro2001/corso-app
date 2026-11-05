import type { VehicleCategory } from '../../shared/domain/vehicle-category.js';

// Paramètres de prix d'une catégorie de véhicule, réglables dans le back-office.
export interface VehicleTariff {
  category: VehicleCategory;
  baseFare: number; // FCFA
  perKm: number; // FCFA par km routier
  handlingPerPerson: number; // FCFA par manutentionnaire
  urgencySurcharge: number; // FCFA
  waitingFeePer15Min: number; // FCFA par tranche de 15 min au-delà du temps gratuit
}

export interface PricingSettings {
  commissionRate: number; // 0.12 = 12 %
  freeWaitingMinutes: number;
  roundingStep: number; // FCFA
}

export interface QuoteRequest {
  category: VehicleCategory;
  distanceKm: number;
  handlers: number;
  urgent: boolean;
}

export interface Quote {
  category: VehicleCategory;
  price: number;
  commission: number;
  carrierPayout: number;
}

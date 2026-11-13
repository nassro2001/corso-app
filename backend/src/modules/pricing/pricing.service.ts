import {
  Inject,
  Injectable,
  NotFoundException,
  BadRequestException,
} from '@nestjs/common';
import type {
  Quote,
  QuoteRequest,
  PricingSettings,
  VehicleTariff,
} from './pricing.types.js';
import {
  TARIFF_REPOSITORY,
  type TariffRepository,
} from './tariff.repository.js';

// Prix = base + distance × tarif/km + manutention + majoration urgence,
// arrondi au palier supérieur (cadrage, section 6).
export function computeQuote(
  request: QuoteRequest,
  tariff: VehicleTariff,
  settings: PricingSettings,
): Quote {
  if (request.distanceKm < 0 || request.handlers < 0) {
    throw new BadRequestException(
      'Distance et nombre de manutentionnaires doivent être positifs',
    );
  }
  const raw =
    tariff.baseFare +
    request.distanceKm * tariff.perKm +
    request.handlers * tariff.handlingPerPerson +
    (request.urgent ? tariff.urgencySurcharge : 0);
  const price = Math.ceil(raw / settings.roundingStep) * settings.roundingStep;
  const commission = Math.round(price * settings.commissionRate);
  return {
    category: request.category,
    price,
    commission,
    carrierPayout: price - commission,
  };
}

// Frais d'attente ajoutés en fin de course, par tranche de 15 minutes entamée.
export function computeWaitingFee(
  waitedMinutes: number,
  tariff: VehicleTariff,
  settings: PricingSettings,
): number {
  const billable = Math.max(0, waitedMinutes - settings.freeWaitingMinutes);
  return Math.ceil(billable / 15) * tariff.waitingFeePer15Min;
}

@Injectable()
export class PricingService {
  constructor(
    @Inject(TARIFF_REPOSITORY) private readonly tariffs: TariffRepository,
  ) {}

  /** Prix d'un manutentionnaire pour ce véhicule (affiché dans l'appli). */
  async handlingPerPerson(category: QuoteRequest['category']): Promise<number> {
    return (await this.tariffs.findTariff(category))?.handlingPerPerson ?? 0;
  }

  async quote(request: QuoteRequest): Promise<Quote> {
    const tariff = await this.tariffs.findTariff(request.category);
    if (!tariff) {
      throw new NotFoundException(
        `Aucun tarif configuré pour ${request.category}`,
      );
    }
    return computeQuote(request, tariff, await this.tariffs.getSettings());
  }
}

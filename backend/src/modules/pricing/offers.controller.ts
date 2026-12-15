import {
  BadRequestException,
  Body,
  Controller,
  ForbiddenException,
  HttpCode,
  Inject,
  Post,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiBody,
  ApiForbiddenResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { CarrierDirectory } from '../carriers/index.js';
import { CurrentUser, type AccessClaims } from '../identity/index.js';
import { ALL_VEHICLE_CATEGORIES } from '../../shared/domain/vehicle-category.js';
import { parseBody } from '../../shared/validation/parse-body.js';
import { OfferBook } from './offer-book.js';
import { buildOffers, MAX_PICKUP_KM } from './offer-pricing.js';
import {
  OfferListResponse,
  OfferRequestBody,
  offerRequestSchema,
} from './offer.dto.js';
import { inIvoryCoast, ROUTE_PROVIDER, type RouteProvider } from './routing.js';

/** Durée de validité des offres. */
const OFFER_TTL_MINUTES = 15;

@ApiTags('Commande')
@ApiBearerAuth()
@Controller('offres')
export class OffersController {
  constructor(
    @Inject(CarrierDirectory) private readonly carriers: CarrierDirectory,
    @Inject(ROUTE_PROVIDER) private readonly routes: RouteProvider,
    @Inject(OfferBook) private readonly book: OfferBook,
  ) {}

  @Post()
  @HttpCode(200)
  @ApiOperation({
    summary: 'Obtenir les offres des transporteurs',
    description:
      'Calcule le trajet, puis le prix de chaque transporteur disponible avec SES propres tarifs (CORSO n’impose pas de prix). ' +
      'Seuls les transporteurs vérifiés, à moins de 50 km du chargement et avec un véhicule assez grand sont proposés. ' +
      'Les offres sont enregistrées 15 min : la commande en désigne une par son id, le prix ne vient jamais de l’appli.',
  })
  @ApiBody({ type: OfferRequestBody })
  @ApiOkResponse({ type: OfferListResponse })
  @ApiBadRequestResponse({
    description:
      'REQUETE_INVALIDE, DATE_INVALIDE ou HORS_ZONE (hors Côte d’Ivoire).',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiForbiddenResponse({ description: 'RESERVE_AUX_CLIENTS.' })
  async find(
    @CurrentUser() user: AccessClaims,
    @Body() body: unknown,
  ): Promise<OfferListResponse> {
    if (user.role !== 'client') {
      throw new ForbiddenException({
        error: 'RESERVE_AUX_CLIENTS',
        message: 'Les demandes sont réservées aux comptes clients.',
      });
    }
    const input = parseBody(offerRequestSchema, body);
    if (!inIvoryCoast(input.from) || !inIvoryCoast(input.to)) {
      throw new BadRequestException({
        error: 'HORS_ZONE',
        message: "CORSO livre uniquement en Côte d'Ivoire.",
      });
    }
    if (input.scheduledAt) {
      const ahead = input.scheduledAt.getTime() - Date.now();
      if (ahead < -5 * 60_000 || ahead > 30 * 24 * 3600_000) {
        throw new BadRequestException({
          error: 'DATE_INVALIDE',
          message: 'Le chargement se programme dans les 30 prochains jours.',
        });
      }
    }

    // Le véhicule demandé ou un plus grand (la liste est du plus petit au
    // plus grand).
    const vehicles = ALL_VEHICLE_CATEGORIES.slice(
      ALL_VEHICLE_CATEGORIES.indexOf(input.vehicle),
    );
    const [route, settings, available] = await Promise.all([
      this.routes.route(input.from, input.to),
      this.book.settings(),
      this.carriers.available(input.from, vehicles, MAX_PICKUP_KM),
    ]);
    const distanceKm = Math.round(route.distanceKm * 10) / 10;
    const offers = buildOffers(
      available,
      { distanceKm, handlers: input.handlers, pickup: input.from },
      settings,
    );
    const saved = await this.book.save(
      {
        userId: user.userId,
        from: input.from,
        to: input.to,
        goods: input.goods,
        vehicle: input.vehicle,
        handlers: input.handlers,
        scheduledAt: input.scheduledAt,
        route,
        ttlMinutes: OFFER_TTL_MINUTES,
      },
      offers,
    );

    return {
      requestId: saved.id,
      expiresAt: saved.expiresAt.toISOString(),
      distanceKm,
      durationMin: route.durationMin,
      routeSource: route.source,
      freeWaitingMinutes: settings.freeWaitingMinutes,
      // Ni la commission ni la position du transporteur ne sont envoyées.
      offers: offers.map((o, i) => ({
        id: saved.offerIds[i],
        carrier: {
          name: o.carrierName,
          shortName: o.shortName,
          rating: o.rating,
          trips: o.trips,
        },
        vehicle: o.vehicle,
        pickupMinutes: o.pickupMinutes,
        transport: o.transport,
        handling: o.handling,
        price: o.price,
        waitingPer15Min: o.waitingPer15Min,
      })),
    };
  }
}

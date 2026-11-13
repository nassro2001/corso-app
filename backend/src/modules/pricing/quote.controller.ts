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
import pg from 'pg';
import { CurrentUser, type AccessClaims } from '../identity/index.js';
import { ALL_VEHICLE_CATEGORIES } from '../../shared/domain/vehicle-category.js';
import { PG_POOL } from '../../shared/database/database.module.js';
import { parseBody } from '../../shared/validation/parse-body.js';
import { PricingService } from './pricing.service.js';
import { QuoteBody, QuoteResponse, quoteSchema } from './quote.dto.js';
import { inIvoryCoast, ROUTE_PROVIDER, type RouteProvider } from './routing.js';

/** Durée de validité d'un devis. */
const QUOTE_TTL_MINUTES = 15;

@ApiTags('Commande')
@ApiBearerAuth()
@Controller('devis')
export class QuoteController {
  constructor(
    @Inject(PricingService) private readonly pricing: PricingService,
    @Inject(ROUTE_PROVIDER) private readonly routes: RouteProvider,
    @Inject(PG_POOL) private readonly pool: pg.Pool,
  ) {}

  @Post()
  @HttpCode(200)
  @ApiOperation({
    summary: 'Obtenir le prix fixe',
    description:
      "Calcule l'itinéraire (Google Routes, ou estimation locale) puis le prix fixe de chaque véhicule. " +
      'Le devis est enregistré 15 min : la commande le référencera, le prix ne vient jamais de l’appli. ' +
      "Départ et arrivée doivent être en Côte d'Ivoire.",
  })
  @ApiBody({ type: QuoteBody })
  @ApiOkResponse({ type: QuoteResponse })
  @ApiBadRequestResponse({
    description: 'REQUETE_INVALIDE ou HORS_ZONE (hors Côte d’Ivoire).',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiForbiddenResponse({ description: 'RESERVE_AUX_CLIENTS.' })
  async quote(
    @CurrentUser() user: AccessClaims,
    @Body() body: unknown,
  ): Promise<QuoteResponse> {
    if (user.role !== 'client') {
      throw new ForbiddenException({
        error: 'RESERVE_AUX_CLIENTS',
        message: 'Les devis sont réservés aux comptes clients.',
      });
    }
    const input = parseBody(quoteSchema, body);
    if (!inIvoryCoast(input.from) || !inIvoryCoast(input.to)) {
      throw new BadRequestException({
        error: 'HORS_ZONE',
        message: "CORSO livre uniquement en Côte d'Ivoire.",
      });
    }

    const route = await this.routes.route(input.from, input.to);
    const distanceKm = Math.round(route.distanceKm * 10) / 10;
    const quotes = await Promise.all(
      ALL_VEHICLE_CATEGORIES.map((category) =>
        this.pricing.quote({
          category,
          distanceKm,
          handlers: input.handlers,
          urgent: input.urgent,
        }),
      ),
    );

    const { rows } = await this.pool.query<{ id: string; expires_at: Date }>(
      `INSERT INTO pricing.quotes
         (user_id, from_lat, from_lng, to_lat, to_lng, distance_m, duration_s,
          route_source, handlers, urgent, prices, expires_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11,
               now() + make_interval(mins => $12))
       RETURNING id, expires_at`,
      [
        user.userId,
        input.from.lat,
        input.from.lng,
        input.to.lat,
        input.to.lng,
        Math.round(route.distanceKm * 1000),
        route.durationMin * 60,
        route.source,
        input.handlers,
        input.urgent,
        JSON.stringify(
          Object.fromEntries(
            quotes.map((q) => [
              q.category,
              { price: q.price, commission: q.commission },
            ]),
          ),
        ),
        QUOTE_TTL_MINUTES,
      ],
    );

    return {
      id: rows[0].id,
      expiresAt: rows[0].expires_at.toISOString(),
      distanceKm,
      durationMin: route.durationMin,
      routeSource: route.source,
      handlers: input.handlers,
      urgent: input.urgent,
      // La commission reste côté serveur.
      options: await Promise.all(
        quotes.map(async (q) => ({
          category: q.category,
          price: q.price,
          handlingPerPerson: await this.pricing.handlingPerPerson(q.category),
        })),
      ),
    };
  }
}

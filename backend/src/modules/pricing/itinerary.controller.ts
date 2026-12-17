import {
  BadRequestException,
  Controller,
  Get,
  Inject,
  Query,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiOkResponse,
  ApiOperation,
  ApiProperty,
  ApiQuery,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { z } from 'zod';
import { parseBody } from '../../shared/validation/parse-body.js';
import { inIvoryCoast, ROUTE_PROVIDER, type RouteProvider } from './routing.js';

const coordinate = z.coerce.number();

const itinerarySchema = z
  .object({
    fromLat: coordinate.min(-90).max(90),
    fromLng: coordinate.min(-180).max(180),
    toLat: coordinate.min(-90).max(90),
    toLng: coordinate.min(-180).max(180),
  })
  .strict();

class ItineraryResponse {
  @ApiProperty({ type: Number, example: 14.2 })
  distanceKm: number;

  @ApiProperty({
    type: Number,
    example: 45,
    description: 'Durée avec le trafic du moment, en minutes.',
  })
  durationMin: number;

  @ApiProperty({
    type: Number,
    nullable: true,
    example: 12,
    description:
      'Minutes perdues dans les bouchons (durée avec trafic − durée sans trafic). null sans Google.',
  })
  trafficDelayMin: number | null;

  @ApiProperty({
    type: String,
    nullable: true,
    example: 'kxa_@`dxV}AhBoCnEkBzCcAvA',
    description:
      'Tracé de la route au format « encoded polyline » de Google. null sans Google : l’appli dessine alors une ligne simple.',
  })
  polyline: string | null;

  @ApiProperty({
    enum: ['google', 'estimation'],
    example: 'google',
    description:
      'google : trajet routier réel, trafic compris. estimation : calcul local quand Google est indisponible.',
  })
  source: 'google' | 'estimation';
}

/**
 * Trajet réel entre le chargement et la livraison, pour l'afficher sur la
 * carte avant de demander les offres. Même itinéraire (et même cache) que
 * le calcul des offres : demander les offres juste après ne rappelle pas
 * Google.
 */
@ApiTags('Commande')
@ApiBearerAuth()
@Controller('itineraire')
export class ItineraryController {
  constructor(@Inject(ROUTE_PROVIDER) private readonly routes: RouteProvider) {}

  @Get()
  @ApiOperation({
    summary: 'Trajet entre deux points',
    description:
      'Distance, durée avec le trafic du moment, minutes de bouchons et tracé de la route (Google Routes, trajet voiture). ' +
      'Sans Google, renvoie une estimation (source « estimation », tracé null) plutôt qu’une erreur. ' +
      'Point hors de Côte d’Ivoire : HORS_ZONE.',
  })
  @ApiQuery({ name: 'fromLat', example: 5.2939 })
  @ApiQuery({ name: 'fromLng', example: -3.9862 })
  @ApiQuery({ name: 'toLat', example: 5.2605 })
  @ApiQuery({ name: 'toLng', example: -4.002 })
  @ApiOkResponse({ type: ItineraryResponse })
  @ApiBadRequestResponse({ description: 'REQUETE_INVALIDE ou HORS_ZONE.' })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async itinerary(@Query() query: unknown): Promise<ItineraryResponse> {
    const q = parseBody(itinerarySchema, query);
    const from = { lat: q.fromLat, lng: q.fromLng };
    const to = { lat: q.toLat, lng: q.toLng };
    if (!inIvoryCoast(from) || !inIvoryCoast(to)) {
      throw new BadRequestException({
        error: 'HORS_ZONE',
        message: "CORSO livre uniquement en Côte d'Ivoire.",
      });
    }
    const r = await this.routes.route(from, to);
    return {
      distanceKm: Math.round(r.distanceKm * 10) / 10,
      durationMin: r.durationMin,
      trafficDelayMin:
        r.typicalDurationMin == null
          ? null
          : Math.max(0, r.durationMin - r.typicalDurationMin),
      polyline: r.polyline ?? null,
      source: r.source,
    };
  }
}

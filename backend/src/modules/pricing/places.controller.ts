import {
  BadRequestException,
  Controller,
  Get,
  Inject,
  NotFoundException,
  Param,
  Query,
  ServiceUnavailableException,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiProperty,
  ApiQuery,
  ApiServiceUnavailableResponse,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { z } from 'zod';
import { parseBody } from '../../shared/validation/parse-body.js';
import {
  PLACES_PROVIDER,
  PlacesUnavailable,
  type PlacesProvider,
} from './places.js';
import { inIvoryCoast } from './routing.js';

const session = z
  .string()
  .regex(/^[A-Za-z0-9_-]{8,64}$/, 'Jeton de session invalide.');
const coordinate = z.coerce.number();

const searchSchema = z
  .object({
    q: z.string().trim().min(2).max(100),
    session,
    lat: coordinate.min(-90).max(90).optional(),
    lng: coordinate.min(-180).max(180).optional(),
  })
  .strict();

const locateSchema = z
  .object({
    id: z.string().regex(/^[A-Za-z0-9_-]{10,300}$/, 'Identifiant invalide.'),
    session,
  })
  .strict();

class PlaceSuggestionDoc {
  @ApiProperty({ type: String, example: 'ChIJq6qqZdHrwQ8R5qQ5xiZy6b4' })
  id: string;

  @ApiProperty({ type: String, example: "Port autonome d'Abidjan" })
  name: string;

  @ApiProperty({ type: String, example: 'Vridi, Abidjan' })
  area: string;
}

class PlaceSearchResponse {
  @ApiProperty({ type: [PlaceSuggestionDoc] })
  suggestions: PlaceSuggestionDoc[];
}

class PlaceLocationResponse {
  @ApiProperty({ type: String, example: 'ChIJq6qqZdHrwQ8R5qQ5xiZy6b4' })
  id: string;

  @ApiProperty({
    type: String,
    example: "Port autonome d'Abidjan, Abidjan, Côte d'Ivoire",
  })
  address: string;

  @ApiProperty({ type: Number, example: 5.2605 })
  lat: number;

  @ApiProperty({ type: Number, example: -4.002 })
  lng: number;
}

const unavailable = () =>
  new ServiceUnavailableException({
    error: 'RECHERCHE_INDISPONIBLE',
    message:
      "La recherche d'adresse est momentanément indisponible. Réessayez dans un instant.",
  });

/**
 * Recherche d'adresse (Google Places) relayée par le serveur : la clé
 * Google reste sur le serveur, jamais dans l'appli.
 */
@ApiTags('Commande')
@ApiBearerAuth()
@Controller('lieux')
export class PlacesController {
  constructor(
    @Inject(PLACES_PROVIDER) private readonly places: PlacesProvider,
  ) {}

  @Get()
  @ApiOperation({
    summary: 'Rechercher une adresse',
    description:
      "Suggestions Google Places en Côte d'Ivoire, au plus près de lat/lng si donnés. " +
      '« session » : jeton choisi par l’appli (8 à 64 caractères), le même pour la recherche et le choix du lieu (facturation Google par session).',
  })
  @ApiQuery({ name: 'q', example: 'port autonome' })
  @ApiQuery({ name: 'session', example: 'a1b2c3d4e5f6' })
  @ApiQuery({ name: 'lat', required: false, example: 5.2939 })
  @ApiQuery({ name: 'lng', required: false, example: -3.9862 })
  @ApiOkResponse({ type: PlaceSearchResponse })
  @ApiBadRequestResponse({ description: 'REQUETE_INVALIDE.' })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiServiceUnavailableResponse({
    description:
      'RECHERCHE_INDISPONIBLE (pas de clé Google, ou Google en panne).',
  })
  async search(@Query() query: unknown): Promise<PlaceSearchResponse> {
    const input = parseBody(searchSchema, query);
    const near =
      input.lat != null && input.lng != null
        ? { lat: input.lat, lng: input.lng }
        : undefined;
    try {
      return {
        suggestions: await this.places.search(input.q, input.session, near),
      };
    } catch (error) {
      if (error instanceof PlacesUnavailable) throw unavailable();
      throw error;
    }
  }

  @Get(':id')
  @ApiOperation({
    summary: 'Position d’une adresse',
    description:
      "Adresse complète et coordonnées GPS d'une suggestion (même « session » que la recherche).",
  })
  @ApiParam({ name: 'id', example: 'ChIJq6qqZdHrwQ8R5qQ5xiZy6b4' })
  @ApiQuery({ name: 'session', example: 'a1b2c3d4e5f6' })
  @ApiOkResponse({ type: PlaceLocationResponse })
  @ApiBadRequestResponse({ description: 'REQUETE_INVALIDE ou HORS_ZONE.' })
  @ApiNotFoundResponse({ description: 'LIEU_INTROUVABLE.' })
  @ApiServiceUnavailableResponse({ description: 'RECHERCHE_INDISPONIBLE.' })
  async locate(
    @Param('id') id: string,
    @Query() query: Record<string, unknown>,
  ): Promise<PlaceLocationResponse> {
    const input = parseBody(locateSchema, { ...query, id });
    let place;
    try {
      place = await this.places.locate(input.id, input.session);
    } catch (error) {
      if (error instanceof PlacesUnavailable) throw unavailable();
      throw error;
    }
    if (!place) {
      throw new NotFoundException({
        error: 'LIEU_INTROUVABLE',
        message: 'Adresse introuvable.',
      });
    }
    if (!inIvoryCoast(place)) {
      throw new BadRequestException({
        error: 'HORS_ZONE',
        message: "CORSO livre uniquement en Côte d'Ivoire.",
      });
    }
    return place;
  }
}

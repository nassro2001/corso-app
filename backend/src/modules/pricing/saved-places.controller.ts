import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpException,
  Inject,
  NotFoundException,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiBody,
  ApiCreatedResponse,
  ApiNoContentResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiProperty,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { z } from 'zod';
import { CurrentUser, type AccessClaims } from '../identity/index.js';
import { parseBody } from '../../shared/validation/parse-body.js';
import { inIvoryCoast } from './routing.js';
import {
  SavedPlacesRepository,
  type SavedPlaceRow,
} from './saved-places.repository.js';

/** Adresses enregistrées, au plus, par compte. */
export const MAX_SAVED_PLACES = 20;

/** Texte affiché : espaces en trop retirés, caractères de contrôle refusés. */
const text = (max: number) =>
  z
    .string()
    .transform((v) => v.trim().replace(/\s+/g, ' '))
    .pipe(
      z
        .string()
        .max(max)
        .regex(/^[^\p{Cc}<>]*$/u, 'Caractères non autorisés.'),
    );

const label = text(40).pipe(z.string().min(1, 'Donnez un nom à l’adresse.'));

const addSchema = z
  .object({
    label,
    name: text(120).pipe(z.string().min(1)),
    area: text(120).default(''),
    lat: z.number().min(-90).max(90),
    lng: z.number().min(-180).max(180),
  })
  .strict();

const renameSchema = z.object({ label }).strict();

class SavedPlaceResponse {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: '5d1c2e3f-4a5b-4c6d-8e7f-9a0b1c2d3e4f',
  })
  id: string;

  @ApiProperty({ type: String, example: 'Entrepôt Yopougon', maxLength: 40 })
  label: string;

  @ApiProperty({ type: String, example: 'Zone industrielle de Yopougon' })
  name: string;

  @ApiProperty({ type: String, example: 'Yopougon, Abidjan' })
  area: string;

  @ApiProperty({ type: Number, example: 5.3561 })
  lat: number;

  @ApiProperty({ type: Number, example: -4.0742 })
  lng: number;
}

class SavedPlaceListResponse {
  @ApiProperty({ type: [SavedPlaceResponse] })
  places: SavedPlaceResponse[];
}

class AddSavedPlaceBody {
  @ApiProperty({ type: String, example: 'Entrepôt Yopougon', maxLength: 40 })
  label: string;

  @ApiProperty({ type: String, example: 'Zone industrielle de Yopougon' })
  name: string;

  @ApiProperty({
    type: String,
    example: 'Yopougon, Abidjan',
    required: false,
  })
  area?: string;

  @ApiProperty({ type: Number, example: 5.3561 })
  lat: number;

  @ApiProperty({ type: Number, example: -4.0742 })
  lng: number;
}

class RenameSavedPlaceBody {
  @ApiProperty({ type: String, example: 'Maison', maxLength: 40 })
  label: string;
}

const toResponse = (r: SavedPlaceRow): SavedPlaceResponse => ({
  id: r.id,
  label: r.label,
  name: r.name,
  area: r.area,
  lat: r.lat,
  lng: r.lng,
});

const notFound = () =>
  new NotFoundException({
    error: 'ADRESSE_INTROUVABLE',
    message: 'Adresse enregistrée introuvable.',
  });

@ApiTags('Adresses enregistrées')
@ApiBearerAuth()
@Controller('adresses')
export class SavedPlacesController {
  constructor(
    @Inject(SavedPlacesRepository)
    private readonly places: SavedPlacesRepository,
  ) {}

  @Get()
  @ApiOperation({
    summary: 'Mes adresses enregistrées',
    description: 'Dans l’ordre où elles ont été ajoutées.',
  })
  @ApiOkResponse({ type: SavedPlaceListResponse })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async list(
    @CurrentUser() user: AccessClaims,
  ): Promise<SavedPlaceListResponse> {
    return { places: (await this.places.list(user.userId)).map(toResponse) };
  }

  @Post()
  @HttpCode(201)
  @ApiOperation({
    summary: 'Enregistrer une adresse',
    description: `Nom (1 à 40 caractères), adresse et position. ${MAX_SAVED_PLACES} adresses au plus.`,
  })
  @ApiBody({ type: AddSavedPlaceBody })
  @ApiCreatedResponse({ type: SavedPlaceResponse })
  @ApiBadRequestResponse({
    description: 'REQUETE_INVALIDE, ou HORS_ZONE (hors de Côte d’Ivoire).',
  })
  @ApiTooManyRequestsResponse({
    description: `TROP_D_ADRESSES : déjà ${MAX_SAVED_PLACES} adresses.`,
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async add(
    @CurrentUser() user: AccessClaims,
    @Body() body: unknown,
  ): Promise<SavedPlaceResponse> {
    const input = parseBody(addSchema, body);
    if (!inIvoryCoast(input)) {
      throw new BadRequestException({
        error: 'HORS_ZONE',
        message: "CORSO livre uniquement en Côte d'Ivoire.",
      });
    }
    const row = await this.places.add(user.userId, input, MAX_SAVED_PLACES);
    if (!row) {
      throw new HttpException(
        {
          error: 'TROP_D_ADRESSES',
          message: `Vous avez déjà ${MAX_SAVED_PLACES} adresses. Supprimez-en une pour en ajouter une autre.`,
        },
        429,
      );
    }
    return toResponse(row);
  }

  @Patch(':id')
  @ApiOperation({ summary: 'Renommer une adresse enregistrée' })
  @ApiBody({ type: RenameSavedPlaceBody })
  @ApiOkResponse({ type: SavedPlaceResponse })
  @ApiBadRequestResponse({ description: 'REQUETE_INVALIDE.' })
  @ApiNotFoundResponse({
    description: 'ADRESSE_INTROUVABLE (y compris celle d’un autre compte).',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async rename(
    @CurrentUser() user: AccessClaims,
    @Param('id', new ParseUUIDPipe({ exceptionFactory: notFound })) id: string,
    @Body() body: unknown,
  ): Promise<SavedPlaceResponse> {
    const { label } = parseBody(renameSchema, body);
    const row = await this.places.rename(id, user.userId, label);
    if (!row) throw notFound();
    return toResponse(row);
  }

  @Delete(':id')
  @HttpCode(204)
  @ApiOperation({ summary: 'Supprimer une adresse enregistrée' })
  @ApiNoContentResponse({ description: 'Supprimée.' })
  @ApiNotFoundResponse({ description: 'ADRESSE_INTROUVABLE.' })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async remove(
    @CurrentUser() user: AccessClaims,
    @Param('id', new ParseUUIDPipe({ exceptionFactory: notFound })) id: string,
  ): Promise<void> {
    if (!(await this.places.remove(id, user.userId))) throw notFound();
  }
}

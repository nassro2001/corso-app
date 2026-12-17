import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  ForbiddenException,
  Get,
  HttpCode,
  HttpException,
  Inject,
  NotFoundException,
  Param,
  ParseUUIDPipe,
  Post,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiBody,
  ApiConflictResponse,
  ApiCreatedResponse,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { CurrentUser, type AccessClaims } from '../identity/index.js';
import { inIvoryCoast } from '../pricing/index.js';
import { parseBody } from '../../shared/validation/parse-body.js';
import { PhotosRepository } from './photos.repository.js';
import {
  CreateQuoteBody,
  createQuoteSchema,
  QuoteListResponse,
  QuoteResponse,
  toQuoteResponse,
} from './quote.dto.js';
import { QuotesRepository } from './quotes.repository.js';

/** Demandes ouvertes en même temps, au plus, par client. */
export const MAX_OPEN_QUOTES = 5;

function requireClient(user: AccessClaims): void {
  if (user.role !== 'client') {
    throw new ForbiddenException({
      error: 'RESERVE_AUX_CLIENTS',
      message: 'Les devis sont réservés aux comptes clients.',
    });
  }
}

const notFound = () =>
  new NotFoundException({
    error: 'DEVIS_INTROUVABLE',
    message: 'Demande de devis introuvable.',
  });

/**
 * Demandes de devis : pour un chargement que les offres immédiates ne
 * couvrent pas (déménagement, plusieurs trajets, machine…). Les transporteurs
 * y répondront depuis leur appli.
 */
@ApiTags('Devis')
@ApiBearerAuth()
@Controller('devis')
export class QuotesController {
  constructor(
    @Inject(QuotesRepository) private readonly quotes: QuotesRepository,
    @Inject(PhotosRepository) private readonly photos: PhotosRepository,
  ) {}

  @Post()
  @HttpCode(201)
  @ApiOperation({
    summary: 'Demander un devis',
    description:
      'Le client décrit son chargement (10 à 1000 caractères), le trajet, le nombre de trajets et la date. ' +
      `Les transporteurs répondent avec un prix. ${MAX_OPEN_QUOTES} demandes ouvertes au plus.`,
  })
  @ApiBody({ type: CreateQuoteBody })
  @ApiCreatedResponse({ type: QuoteResponse, description: 'Demande envoyée.' })
  @ApiBadRequestResponse({
    description:
      'REQUETE_INVALIDE, HORS_ZONE (chargement ou livraison hors de Côte d’Ivoire), DATE_PASSEE, ou PHOTO_INTROUVABLE.',
  })
  @ApiTooManyRequestsResponse({
    description: `TROP_DE_DEVIS : déjà ${MAX_OPEN_QUOTES} demandes ouvertes.`,
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiForbiddenResponse({ description: 'RESERVE_AUX_CLIENTS.' })
  async create(
    @CurrentUser() user: AccessClaims,
    @Body() body: unknown,
  ): Promise<QuoteResponse> {
    requireClient(user);
    const input = parseBody(createQuoteSchema, body);
    if (!inIvoryCoast(input.pickup) || !inIvoryCoast(input.dropoff)) {
      throw new BadRequestException({
        error: 'HORS_ZONE',
        message: "CORSO livre uniquement en Côte d'Ivoire.",
      });
    }
    const scheduledAt = input.scheduledAt ? new Date(input.scheduledAt) : null;
    if (scheduledAt && scheduledAt.getTime() < Date.now() - 5 * 60_000) {
      throw new BadRequestException({
        error: 'DATE_PASSEE',
        message: 'Cette date est passée. Choisissez une date à venir.',
      });
    }
    if (
      input.photoIds.length &&
      (await this.photos.countAttachable(user.userId, input.photoIds)) !==
        input.photoIds.length
    ) {
      throw new BadRequestException({
        error: 'PHOTO_INTROUVABLE',
        message: "Une photo a expiré ou n'existe pas. Ajoutez-la de nouveau.",
      });
    }
    if ((await this.quotes.countOpen(user.userId)) >= MAX_OPEN_QUOTES) {
      throw new HttpException(
        {
          error: 'TROP_DE_DEVIS',
          message: `Vous avez déjà ${MAX_OPEN_QUOTES} demandes de devis en attente. Retirez-en une pour en envoyer une autre.`,
        },
        429,
      );
    }
    const row = await this.quotes.create({
      clientId: user.userId,
      pickupLabel: input.pickup.label,
      pickupLat: input.pickup.lat,
      pickupLng: input.pickup.lng,
      dropoffName: input.dropoff.name,
      dropoffArea: input.dropoff.area,
      dropoffLat: input.dropoff.lat,
      dropoffLng: input.dropoff.lng,
      goods: input.goods,
      vehicle: input.vehicle,
      trips: input.trips,
      handlers: input.handlers,
      scheduledAt,
      description: input.description,
      photoIds: input.photoIds,
    });
    return toQuoteResponse(row);
  }

  @Get()
  @ApiOperation({
    summary: 'Mes demandes de devis',
    description: 'Les 50 dernières, de la plus récente à la plus ancienne.',
  })
  @ApiOkResponse({ type: QuoteListResponse })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiForbiddenResponse({ description: 'RESERVE_AUX_CLIENTS.' })
  async list(@CurrentUser() user: AccessClaims): Promise<QuoteListResponse> {
    requireClient(user);
    const rows = await this.quotes.mine(user.userId);
    return { quoteRequests: rows.map(toQuoteResponse) };
  }

  @Post(':id/annulation')
  @HttpCode(200)
  @ApiOperation({
    summary: 'Retirer une demande de devis',
    description: 'Possible tant que la demande est ouverte (OPEN).',
  })
  @ApiOkResponse({ type: QuoteResponse, description: 'Demande retirée.' })
  @ApiNotFoundResponse({
    description: 'DEVIS_INTROUVABLE (y compris la demande d’un autre client).',
  })
  @ApiConflictResponse({
    description: 'DEVIS_CLOS : demande déjà retirée ou close.',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async cancel(
    @CurrentUser() user: AccessClaims,
    @Param('id', new ParseUUIDPipe({ exceptionFactory: notFound })) id: string,
  ): Promise<QuoteResponse> {
    requireClient(user);
    const row = await this.quotes.cancel(id, user.userId);
    if (row) return toQuoteResponse(row);
    if (!(await this.quotes.find(id, user.userId))) throw notFound();
    throw new ConflictException({
      error: 'DEVIS_CLOS',
      message: 'Cette demande est déjà retirée ou close.',
    });
  }
}

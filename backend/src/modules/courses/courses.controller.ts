import { randomInt } from 'node:crypto';
import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  ForbiddenException,
  Get,
  GoneException,
  HttpCode,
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
  ApiGoneResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { CurrentUser, type AccessClaims } from '../identity/index.js';
import { QuoteBook } from '../pricing/index.js';
import { parseBody } from '../../shared/validation/parse-body.js';
import {
  CancelCourseBody,
  cancelCourseSchema,
  CourseListResponse,
  CourseResponse,
  CreateCourseBody,
  createCourseSchema,
  toCourseResponse,
} from './course.dto.js';
import { canTransition, CourseStatus } from './course-status.js';
import { CoursesRepository } from './courses.repository.js';

/** Statuts depuis lesquels le client peut encore annuler (avant chargement). */
const CANCELLABLE = Object.values(CourseStatus).filter((s) =>
  canTransition(s, CourseStatus.Cancelled),
);

function requireClient(user: AccessClaims): void {
  if (user.role !== 'client') {
    throw new ForbiddenException({
      error: 'RESERVE_AUX_CLIENTS',
      message: 'Les commandes sont réservées aux comptes clients.',
    });
  }
}

const notFound = () =>
  new NotFoundException({
    error: 'COURSE_INTROUVABLE',
    message: 'Commande introuvable.',
  });

@ApiTags('Commande')
@ApiBearerAuth()
@Controller('courses')
export class CoursesController {
  constructor(
    @Inject(CoursesRepository) private readonly courses: CoursesRepository,
    @Inject(QuoteBook) private readonly quotes: QuoteBook,
  ) {}

  @Post()
  @HttpCode(201)
  @ApiOperation({
    summary: 'Commander',
    description:
      'Crée la course à partir d’un devis (POST /api/devis) : le prix est celui du devis pour le véhicule choisi. ' +
      'Aucun paiement à la commande : le client paie au chargement. La course part en recherche de transporteur (SEARCHING). ' +
      'Renvoyer la même demande avec le même devis redonne la même course (pas de doublon).',
  })
  @ApiBody({ type: CreateCourseBody })
  @ApiCreatedResponse({ type: CourseResponse, description: 'Commande créée.' })
  @ApiBadRequestResponse({ description: 'REQUETE_INVALIDE ou DATE_INVALIDE.' })
  @ApiNotFoundResponse({ description: 'DEVIS_INTROUVABLE.' })
  @ApiGoneResponse({ description: 'DEVIS_EXPIRE : demander un nouveau devis.' })
  @ApiConflictResponse({ description: 'DEVIS_DEJA_UTILISE.' })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiForbiddenResponse({ description: 'RESERVE_AUX_CLIENTS.' })
  async create(
    @CurrentUser() user: AccessClaims,
    @Body() body: unknown,
  ): Promise<CourseResponse> {
    requireClient(user);
    const input = parseBody(createCourseSchema, body);
    if (input.scheduledAt) {
      const ahead = input.scheduledAt.getTime() - Date.now();
      if (ahead < -5 * 60_000 || ahead > 30 * 24 * 3600_000) {
        throw new BadRequestException({
          error: 'DATE_INVALIDE',
          message: 'Le chargement se programme dans les 30 prochains jours.',
        });
      }
    }

    const taken = await this.quotes.take(
      input.quoteId,
      user.userId,
      input.vehicle,
    );
    if (taken === 'DEVIS_DEJA_UTILISE') {
      // Double appui ou réseau qui renvoie la requête : même course.
      const existing = await this.courses.findByQuote(
        input.quoteId,
        user.userId,
      );
      if (
        existing &&
        existing.vehicle === input.vehicle &&
        existing.status !== CourseStatus.Cancelled
      ) {
        return toCourseResponse(existing);
      }
      throw new ConflictException({
        error: 'DEVIS_DEJA_UTILISE',
        message: 'Ce devis a déjà servi pour une commande.',
      });
    }
    if (taken === 'DEVIS_EXPIRE') {
      throw new GoneException({
        error: 'DEVIS_EXPIRE',
        message: 'Le prix a expiré. Un nouveau prix va être calculé.',
      });
    }
    if (taken === 'DEVIS_INTROUVABLE') {
      throw new NotFoundException({
        error: 'DEVIS_INTROUVABLE',
        message: 'Devis introuvable.',
      });
    }

    try {
      const row = await this.courses.create({
        clientId: user.userId,
        quoteId: taken.quoteId,
        vehicle: input.vehicle,
        price: taken.price,
        commission: taken.commission,
        handlers: taken.handlers,
        pickupLabel: input.pickupLabel,
        pickupLat: taken.from.lat,
        pickupLng: taken.from.lng,
        dropoffName: input.destination.name,
        dropoffArea: input.destination.area,
        dropoffLandmark: input.destination.landmark,
        dropoffLat: taken.to.lat,
        dropoffLng: taken.to.lng,
        distanceM: taken.distanceM,
        durationS: taken.durationS,
        scheduledAt: input.scheduledAt,
        deliveryCode: randomInt(0, 10_000).toString().padStart(4, '0'),
      });
      return toCourseResponse(row);
    } catch (error) {
      await this.quotes.release(taken.quoteId);
      throw error;
    }
  }

  @Get()
  @ApiOperation({
    summary: 'Mes commandes',
    description:
      'Les 50 dernières commandes du client, de la plus récente à la plus ancienne.',
  })
  @ApiOkResponse({ type: CourseListResponse })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiForbiddenResponse({ description: 'RESERVE_AUX_CLIENTS.' })
  async list(@CurrentUser() user: AccessClaims): Promise<CourseListResponse> {
    requireClient(user);
    const rows = await this.courses.listForClient(user.userId, 50);
    return { courses: rows.map(toCourseResponse) };
  }

  @Get(':id')
  @ApiOperation({ summary: 'Une commande' })
  @ApiOkResponse({ type: CourseResponse })
  @ApiNotFoundResponse({
    description:
      'COURSE_INTROUVABLE (y compris la commande d’un autre client).',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async get(
    @CurrentUser() user: AccessClaims,
    @Param('id', new ParseUUIDPipe({ exceptionFactory: notFound })) id: string,
  ): Promise<CourseResponse> {
    requireClient(user);
    const row = await this.courses.findForClient(id, user.userId);
    if (!row) throw notFound();
    return toCourseResponse(row);
  }

  @Post(':id/annulation')
  @HttpCode(200)
  @ApiOperation({
    summary: 'Annuler une commande',
    description:
      'Possible jusqu’au chargement (tant que la marchandise n’est pas dans le camion). Rien n’a été payé : aucun remboursement à faire.',
  })
  @ApiBody({ type: CancelCourseBody, required: false })
  @ApiOkResponse({ type: CourseResponse, description: 'Commande annulée.' })
  @ApiNotFoundResponse({ description: 'COURSE_INTROUVABLE.' })
  @ApiConflictResponse({
    description:
      'ANNULATION_IMPOSSIBLE : marchandise déjà chargée, livrée ou commande déjà annulée.',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async cancel(
    @CurrentUser() user: AccessClaims,
    @Param('id', new ParseUUIDPipe({ exceptionFactory: notFound })) id: string,
    @Body() body: unknown,
  ): Promise<CourseResponse> {
    requireClient(user);
    const input = parseBody(cancelCourseSchema, body ?? {});
    const row = await this.courses.transition({
      id,
      clientId: user.userId,
      from: CANCELLABLE,
      to: CourseStatus.Cancelled,
      actor: 'client',
      reason: input.reason || null,
    });
    if (row) return toCourseResponse(row);
    if (!(await this.courses.findForClient(id, user.userId))) throw notFound();
    throw new ConflictException({
      error: 'ANNULATION_IMPOSSIBLE',
      message:
        'Cette commande ne peut plus être annulée : la marchandise est déjà chargée ou la commande est terminée.',
    });
  }
}

import {
  BadRequestException,
  Body,
  Controller,
  ForbiddenException,
  Get,
  Headers,
  HttpCode,
  HttpException,
  Inject,
  NotFoundException,
  Param,
  ParseUUIDPipe,
  Post,
  Res,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiBody,
  ApiConsumes,
  ApiCreatedResponse,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiProduces,
  ApiProperty,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import type { Response } from 'express';
import { CurrentUser, type AccessClaims } from '../identity/index.js';
import { PhotosRepository, type PhotoType } from './photos.repository.js';

/** Taille maximale d'une photo (l'appli les réduit avant l'envoi). */
export const MAX_PHOTO_BYTES = 2 * 1024 * 1024;
/** Photos au plus par course. */
export const MAX_PHOTOS_PER_COURSE = 4;
/** Photos en attente de commande au plus, par client. */
const MAX_PENDING = 20;

/** Le type annoncé doit correspondre au contenu (signature du fichier). */
function sniff(bytes: Buffer): PhotoType | null {
  if (
    bytes.length > 3 &&
    bytes[0] === 0xff &&
    bytes[1] === 0xd8 &&
    bytes[2] === 0xff
  )
    return 'image/jpeg';
  if (
    bytes
      .subarray(0, 8)
      .equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
  )
    return 'image/png';
  if (
    bytes.subarray(0, 4).toString('ascii') === 'RIFF' &&
    bytes.subarray(8, 12).toString('ascii') === 'WEBP'
  )
    return 'image/webp';
  return null;
}

export class PhotoCreatedResponse {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: '7b1f0c2e-5a4d-4e8f-9c3b-1d2e3f4a5b6c',
  })
  id: string;
}

const invalidPhoto = () =>
  new BadRequestException({
    error: 'PHOTO_INVALIDE',
    message: 'Envoyez une photo JPEG, PNG ou WebP de 2 Mo au plus.',
  });

@ApiTags('Commande')
@ApiBearerAuth()
@Controller('photos')
export class PhotosController {
  constructor(
    @Inject(PhotosRepository) private readonly photos: PhotosRepository,
  ) {}

  @Post()
  @HttpCode(201)
  @ApiOperation({
    summary: 'Envoyer une photo de la marchandise',
    description:
      'Corps : l’image elle-même (pas de JSON), avec Content-Type image/jpeg, image/png ou image/webp ; 2 Mo au plus. ' +
      'Renvoie son identifiant, à passer dans `photoIds` de POST /api/courses (4 photos au plus par commande). ' +
      'Une photo jamais commandée est effacée au bout d’un jour.',
  })
  @ApiConsumes('image/jpeg', 'image/png', 'image/webp')
  @ApiBody({
    schema: { type: 'string', format: 'binary' },
    description: 'Le fichier image.',
  })
  @ApiCreatedResponse({
    type: PhotoCreatedResponse,
    description: 'Photo enregistrée.',
  })
  @ApiBadRequestResponse({
    description:
      'PHOTO_INVALIDE : pas une image JPEG, PNG ou WebP, ou plus de 2 Mo.',
  })
  @ApiTooManyRequestsResponse({
    description: 'TROP_DE_PHOTOS : 20 photos en attente de commande au plus.',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  @ApiForbiddenResponse({ description: 'RESERVE_AUX_CLIENTS.' })
  async upload(
    @CurrentUser() user: AccessClaims,
    @Headers('content-type') contentType: string | undefined,
    @Body() body: unknown,
  ): Promise<PhotoCreatedResponse> {
    requireClient(user);
    if (
      !Buffer.isBuffer(body) ||
      body.length === 0 ||
      body.length > MAX_PHOTO_BYTES
    ) {
      throw invalidPhoto();
    }
    const type = sniff(body);
    if (!type || (contentType ?? '').split(';')[0].trim() !== type) {
      throw invalidPhoto();
    }
    if ((await this.photos.countPending(user.userId)) >= MAX_PENDING) {
      throw new HttpException(
        {
          error: 'TROP_DE_PHOTOS',
          message: 'Trop de photos en attente. Passez d’abord votre commande.',
        },
        429,
      );
    }
    return { id: await this.photos.add(user.userId, type, body) };
  }

  @Get(':id')
  @ApiOperation({
    summary: 'Voir une photo',
    description:
      'L’image, telle qu’envoyée. Réservée au client qui l’a envoyée.',
  })
  @ApiProduces('image/jpeg', 'image/png', 'image/webp')
  @ApiOkResponse({ description: 'L’image.' })
  @ApiNotFoundResponse({
    description: 'PHOTO_INTROUVABLE (y compris la photo d’un autre client).',
  })
  @ApiUnauthorizedResponse({ description: 'NON_AUTHENTIFIE.' })
  async get(
    @CurrentUser() user: AccessClaims,
    @Param('id', new ParseUUIDPipe({ exceptionFactory: () => photoNotFound() }))
    id: string,
    @Res() res: Response,
  ): Promise<void> {
    requireClient(user);
    const photo = await this.photos.find(id, user.userId);
    if (!photo) throw photoNotFound();
    res.setHeader('Content-Type', photo.content_type);
    // Une photo ne change jamais : l'appli peut la garder en cache (privé).
    res.setHeader('Cache-Control', 'private, max-age=86400, immutable');
    res.send(photo.bytes);
  }
}

const photoNotFound = () =>
  new NotFoundException({
    error: 'PHOTO_INTROUVABLE',
    message: 'Photo introuvable.',
  });

function requireClient(user: AccessClaims): void {
  if (user.role !== 'client') {
    throw new ForbiddenException({
      error: 'RESERVE_AUX_CLIENTS',
      message: 'Les commandes sont réservées aux comptes clients.',
    });
  }
}

import { BadRequestException } from '@nestjs/common';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

// Schémas de validation (stricts : tout champ inconnu est refusé) et
// classes de documentation OpenAPI correspondantes.

const channel = z.enum(['sms', 'email']);

export const requestCodeSchema = z
  .object({
    channel,
    destination: z.string().min(3).max(254),
    purpose: z.enum(['login', 'signup']).optional(),
  })
  .strict();

export const verifyCodeSchema = z
  .object({
    channel,
    destination: z.string().min(3).max(254),
    code: z.string().regex(/^\d{6}$/, 'Le code fait 6 chiffres.'),
    deviceName: z.string().max(80).optional(),
  })
  .strict();

export const refreshSchema = z
  .object({ refreshToken: z.string().min(20).max(200) })
  .strict();

/** Valide le corps de la requête ; 400 explicite sinon. */
export function parseBody<T>(schema: z.ZodType<T>, body: unknown): T {
  const result = schema.safeParse(body);
  if (!result.success) {
    throw new BadRequestException({
      error: 'REQUETE_INVALIDE',
      message: 'Requête invalide.',
      details: result.error.issues.map((i) => ({
        field: i.path.join('.'),
        message: i.message,
      })),
    });
  }
  return result.data;
}

// --- Documentation (OpenAPI / Postman) ---------------------------------------

export class RequestCodeBody {
  @ApiProperty({
    enum: ['sms', 'email'],
    example: 'sms',
    description: 'Canal de réception du code.',
  })
  channel: 'sms' | 'email';

  @ApiProperty({
    type: String,
    example: '0708123456',
    description:
      'Mobile ivoirien (01, 05 ou 07 ; formats « 0708123456 », « +2250708123456 » acceptés) ou adresse e-mail.',
  })
  destination: string;
}

export class RequestCodeBodyWithPurpose extends RequestCodeBody {
  @ApiPropertyOptional({
    enum: ['login', 'signup'],
    example: 'login',
    description:
      "login (« J'ai déjà un compte ») : refusé avec 404 COMPTE_INTROUVABLE si aucun compte n'utilise ce numéro ou cet e-mail, et aucun code n'est envoyé. " +
      'signup ou absent : le compte est créé à la vérification du code s’il n’existe pas.',
  })
  purpose?: 'login' | 'signup';
}

export class RequestCodeResponse {
  @ApiProperty({
    type: Number,
    example: 600,
    description: 'Validité du code, en secondes.',
  })
  expiresIn: number;

  @ApiProperty({
    type: Number,
    example: 30,
    description: 'Délai avant de pouvoir redemander un code, en secondes.',
  })
  resendIn: number;
}

export class VerifyCodeBody extends RequestCodeBody {
  @ApiProperty({
    type: String,
    example: '123456',
    description: 'Code à 6 chiffres reçu.',
  })
  code: string;

  @ApiPropertyOptional({
    type: String,
    example: 'Pixel 8 de Awa',
    description: "Nom de l'appareil, affiché dans « Mes appareils ».",
  })
  deviceName?: string;
}

export class TokensResponse {
  @ApiProperty({
    type: String,
    example: 'eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCJ9…',
    description:
      "Jeton d'accès (JWT ES256), à envoyer dans « Authorization: Bearer … ».",
  })
  accessToken: string;

  @ApiProperty({
    type: Number,
    example: 900,
    description: "Durée de vie du jeton d'accès, en secondes.",
  })
  accessTokenExpiresIn: number;

  @ApiProperty({
    type: String,
    example: 'q7mY0Zx3…',
    description:
      'Jeton de renouvellement (opaque, usage unique). À garder dans le coffre-fort du téléphone.',
  })
  refreshToken: string;

  @ApiProperty({ enum: ['Bearer'], example: 'Bearer' })
  tokenType: 'Bearer';
}

export class UserResponse {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: '6f1c2a4e-0b7d-4c1e-9a55-3c2f1d7e8b90',
  })
  id: string;

  @ApiProperty({ type: String, nullable: true, example: '+2250708123456' })
  phone: string | null;

  @ApiProperty({ type: String, nullable: true, example: null })
  email: string | null;

  @ApiProperty({
    enum: ['client', 'carrier', 'operator', 'admin'],
    example: 'client',
  })
  role: string;

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-11-12T16:30:00.000Z',
  })
  createdAt: string;

  @ApiProperty({
    type: Boolean,
    example: false,
    description:
      "Le profil (prénom, nom, type) est renseigné. false : l'appli ouvre l'écran Profil.",
  })
  profileComplete: boolean;
}

export class VerifyCodeResponse extends TokensResponse {
  @ApiProperty({
    type: Boolean,
    example: true,
    description:
      "true : premier passage, l'appli ouvre le Profil ; false : direction l'Accueil.",
  })
  isNewUser: boolean;

  @ApiProperty({ type: UserResponse })
  user: UserResponse;
}

export class RefreshBody {
  @ApiProperty({ type: String, example: 'q7mY0Zx3…' })
  refreshToken: string;
}

export class ErrorResponse {
  @ApiProperty({ type: Number, example: 400 })
  statusCode: number;

  @ApiProperty({
    type: String,
    example: 'CODE_INVALIDE',
    description: "Code d'erreur stable, à utiliser dans l'appli.",
  })
  error: string;

  @ApiProperty({ type: String, example: 'Code incorrect ou expiré.' })
  message: string;

  @ApiPropertyOptional({ type: Number, example: 4 })
  attemptsLeft?: number;

  @ApiPropertyOptional({
    type: Number,
    example: 30,
    description:
      "Secondes à attendre (erreur 429), aussi dans l'en-tête Retry-After.",
  })
  retryAfter?: number;
}

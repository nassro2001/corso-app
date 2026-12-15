import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

// Profil client : validation stricte (tout champ inconnu est refusé) et
// documentation OpenAPI correspondante.

/** Espaces en trop retirés : «  Awa   Koné » → « Awa Koné ». */
const tidy = (value: string) => value.trim().replace(/\s+/g, ' ');

// Lettres (accents compris), espaces, apostrophes, traits d'union et points.
const personName = (label: string) =>
  z
    .string()
    .transform(tidy)
    .pipe(
      z
        .string()
        .min(1, `${label} obligatoire.`)
        .max(50, `${label} : 50 caractères maximum.`)
        .regex(
          /^\p{L}[\p{L}\p{M} '’.-]*$/u,
          `${label} : lettres, espaces, apostrophes et traits d'union uniquement.`,
        ),
    );

const companyName = z
  .string()
  .transform(tidy)
  .pipe(
    z
      .string()
      .min(2, "Nom de l'entreprise : 2 caractères minimum.")
      .max(100, "Nom de l'entreprise : 100 caractères maximum.")
      .regex(
        /^[\p{L}\p{M}\p{N}][\p{L}\p{M}\p{N} &'’.,()/+-]*$/u,
        "Nom de l'entreprise : caractères non autorisés.",
      ),
  );

export const profileSchema = z
  .object({
    firstName: personName('Prénom'),
    lastName: personName('Nom'),
    type: z.enum(['INDIVIDUAL', 'BUSINESS']),
    companyName: companyName.nullish(),
  })
  .strict()
  .superRefine((value, ctx) => {
    if (value.type === 'BUSINESS' && !value.companyName) {
      ctx.addIssue({
        code: 'custom',
        path: ['companyName'],
        message: "Nom de l'entreprise obligatoire pour un compte entreprise.",
      });
    }
    if (value.type === 'INDIVIDUAL' && value.companyName) {
      ctx.addIssue({
        code: 'custom',
        path: ['companyName'],
        message: "Un particulier n'a pas de nom d'entreprise.",
      });
    }
  })
  .transform((value) => ({ ...value, companyName: value.companyName ?? null }));

export type ProfileInput = z.output<typeof profileSchema>;

// --- Documentation (OpenAPI / Postman) ---------------------------------------

export class ProfileBody {
  @ApiProperty({
    type: String,
    example: 'Awa',
    maxLength: 50,
    description: "Lettres, espaces, apostrophes et traits d'union.",
  })
  firstName: string;

  @ApiProperty({ type: String, example: 'Koné', maxLength: 50 })
  lastName: string;

  @ApiProperty({
    enum: ['INDIVIDUAL', 'BUSINESS'],
    example: 'BUSINESS',
    description: 'INDIVIDUAL : particulier ; BUSINESS : entreprise.',
  })
  type: 'INDIVIDUAL' | 'BUSINESS';

  @ApiPropertyOptional({
    type: String,
    nullable: true,
    example: 'Ets Koné & Fils',
    minLength: 2,
    maxLength: 100,
    description: 'Obligatoire pour BUSINESS, absent ou null pour INDIVIDUAL.',
  })
  companyName?: string | null;
}

export class ProfileResponse {
  @ApiProperty({ type: String, example: 'Awa' })
  firstName: string;

  @ApiProperty({ type: String, example: 'Koné' })
  lastName: string;

  @ApiProperty({ enum: ['INDIVIDUAL', 'BUSINESS'], example: 'BUSINESS' })
  type: 'INDIVIDUAL' | 'BUSINESS';

  @ApiProperty({ type: String, nullable: true, example: 'Ets Koné & Fils' })
  companyName: string | null;

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-11-13T14:05:00.000Z',
  })
  updatedAt: string;
}

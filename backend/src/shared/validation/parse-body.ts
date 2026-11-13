import { BadRequestException } from '@nestjs/common';
import type { z } from 'zod';

/** Valide le corps de la requête ; 400 REQUETE_INVALIDE détaillé sinon. */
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

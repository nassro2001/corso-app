import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';
import { ALL_VEHICLE_CATEGORIES } from '../../shared/domain/vehicle-category.js';

const point = z
  .object({
    lat: z.number().min(-90).max(90),
    lng: z.number().min(-180).max(180),
  })
  .strict();

export const quoteSchema = z
  .object({
    from: point,
    to: point,
    handlers: z.number().int().min(0).max(4).default(0),
    urgent: z.boolean().default(false),
  })
  .strict();

export type QuoteInput = z.output<typeof quoteSchema>;

// --- Documentation (OpenAPI / Postman) ---------------------------------------

export class PointBody {
  @ApiProperty({ type: Number, example: 5.2939, description: 'Latitude.' })
  lat: number;

  @ApiProperty({ type: Number, example: -3.9862, description: 'Longitude.' })
  lng: number;
}

export class QuoteBody {
  @ApiProperty({ type: PointBody, description: 'Point de chargement.' })
  from: PointBody;

  @ApiProperty({
    type: PointBody,
    example: { lat: 5.2605, lng: -4.002 },
    description: 'Point de livraison.',
  })
  to: PointBody;

  @ApiPropertyOptional({
    type: Number,
    minimum: 0,
    maximum: 4,
    default: 0,
    example: 2,
    description: 'Manutentionnaires demandés.',
  })
  handlers?: number;

  @ApiPropertyOptional({ type: Boolean, default: false, example: false })
  urgent?: boolean;
}

export class QuoteOption {
  @ApiProperty({ enum: ALL_VEHICLE_CATEGORIES, example: 'TRUCK_3_5T' })
  category: string;

  @ApiProperty({
    type: Number,
    example: 38500,
    description: 'Prix fixe TTC en FCFA, manutention et urgence comprises.',
  })
  price: number;

  @ApiProperty({
    type: Number,
    example: 3000,
    description: 'Prix d’un manutentionnaire pour ce véhicule (information).',
  })
  handlingPerPerson: number;
}

export class QuoteResponse {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: 'b3c1f0e2-7a4d-4f1e-9c2b-5d8e6a1f4c37',
    description: 'À joindre à la commande : le prix est celui du devis.',
  })
  id: string;

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-11-13T15:25:00.000Z',
    description: 'Le devis est valable 15 minutes.',
  })
  expiresAt: string;

  @ApiProperty({ type: Number, example: 14.2, description: 'Km par la route.' })
  distanceKm: number;

  @ApiProperty({ type: Number, example: 45, description: 'Durée estimée.' })
  durationMin: number;

  @ApiProperty({
    enum: ['google', 'estimation'],
    example: 'estimation',
    description:
      'google : itinéraire Google Routes ; estimation : calcul local (sans clé Google ou si Google ne répond pas).',
  })
  routeSource: 'google' | 'estimation';

  @ApiProperty({ type: Number, example: 2 })
  handlers: number;

  @ApiProperty({ type: Boolean, example: false })
  urgent: boolean;

  @ApiProperty({
    type: [QuoteOption],
    description:
      'Un prix par catégorie de véhicule, du plus petit au plus grand.',
  })
  options: QuoteOption[];
}

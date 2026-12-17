import { ApiProperty } from '@nestjs/swagger';
import { z } from 'zod';
import { ALL_GOODS_TYPES } from '../../shared/domain/goods.js';
import { ALL_VEHICLE_CATEGORIES } from '../../shared/domain/vehicle-category.js';
import { PlacePoint } from './course.dto.js';
import type { QuoteRow, QuoteStatus } from './quotes.repository.js';

/** Texte : espaces en trop retirés, caractères de contrôle refusés. */
const text = (max: number) =>
  z
    .string()
    .transform((v) => v.trim().replace(/[ \t]+/g, ' '))
    .pipe(
      z
        .string()
        .max(max)
        .regex(/^[^\p{Cc}<>]*$/u, 'Caractères non autorisés.'),
    );

/** Description : retours à la ligne permis (liste d'objets). */
const description = z
  .string()
  .transform((v) =>
    v
      .replace(/\r\n?/g, '\n')
      .split('\n')
      .map((l) => l.trim().replace(/[ \t]+/g, ' '))
      .join('\n')
      .replace(/\n{3,}/g, '\n\n')
      .trim(),
  )
  .pipe(
    z
      .string()
      .min(
        10,
        'Décrivez votre chargement en quelques mots (10 caractères au moins).',
      )
      .max(1000)
      .regex(/^[^<>]*$/, 'Caractères non autorisés.')
      .refine(
        // Contrôles interdits, sauf le retour à la ligne.
        (v) => !/[^\P{Cc}\n]/u.test(v),
        'Caractères non autorisés.',
      ),
  );

const lat = z.number().min(-90).max(90);
const lng = z.number().min(-180).max(180);

export const createQuoteSchema = z
  .object({
    pickup: z
      .object({ label: text(120).pipe(z.string().min(1)), lat, lng })
      .strict(),
    dropoff: z
      .object({
        name: text(120).pipe(z.string().min(1)),
        area: text(120).default(''),
        lat,
        lng,
      })
      .strict(),
    goods: z.enum(ALL_GOODS_TYPES),
    vehicle: z.enum(ALL_VEHICLE_CATEGORIES).nullable().default(null),
    trips: z.number().int().min(1).max(20).default(1),
    handlers: z.number().int().min(0).max(10).default(0),
    scheduledAt: z.iso.datetime({ offset: true }).nullable().default(null),
    description,
    photoIds: z
      .array(z.uuid())
      .max(4, '4 photos au plus.')
      .refine((ids) => new Set(ids).size === ids.length, 'Photo en double.')
      .default([]),
  })
  .strict();

export type CreateQuoteInput = z.output<typeof createQuoteSchema>;

// --- Documentation et réponse ---------------------------------------------------

export class QuoteDropoff {
  @ApiProperty({ type: String, example: 'Riviera 3' })
  name: string;

  @ApiProperty({ type: String, example: 'Cocody, Abidjan' })
  area: string;

  @ApiProperty({ type: Number, example: 5.3698 })
  lat: number;

  @ApiProperty({ type: Number, example: -3.9478 })
  lng: number;
}

export class QuoteResponse {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: '3c9e7f1a-2b4d-4e6f-8a1c-5d7e9f0b2c4a',
  })
  id: string;

  @ApiProperty({
    enum: ['OPEN', 'CANCELLED', 'CLOSED'],
    example: 'OPEN',
    description:
      'OPEN : les transporteurs peuvent répondre ; CANCELLED : retirée par le client ; CLOSED : devis accepté ou demande expirée.',
  })
  status: QuoteStatus;

  @ApiProperty({ type: PlacePoint })
  pickup: PlacePoint;

  @ApiProperty({ type: QuoteDropoff })
  dropoff: QuoteDropoff;

  @ApiProperty({ enum: ALL_GOODS_TYPES, example: 'FURNITURE' })
  goods: string;

  @ApiProperty({
    enum: ALL_VEHICLE_CATEGORIES,
    nullable: true,
    example: 'TRUCK_5T',
    description: 'Véhicule souhaité ; null si le client laisse choisir.',
  })
  vehicle: string | null;

  @ApiProperty({ type: Number, example: 2 })
  trips: number;

  @ApiProperty({ type: Number, example: 2 })
  handlers: number;

  @ApiProperty({
    type: String,
    format: 'date-time',
    nullable: true,
    example: '2026-12-20T08:00:00.000Z',
  })
  scheduledAt: string | null;

  @ApiProperty({
    type: String,
    example:
      'Déménagement 3 pièces : frigo, armoire, lit, 20 cartons.\n2e étage sans ascenseur.',
  })
  description: string;

  @ApiProperty({ type: [String], example: [] })
  photoIds: string[];

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-12-16T11:30:00.000Z',
  })
  createdAt: string;

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-12-16T11:30:00.000Z',
  })
  updatedAt: string;
}

export class QuoteListResponse {
  @ApiProperty({ type: [QuoteResponse] })
  quoteRequests: QuoteResponse[];
}

export class CreateQuoteBody {
  @ApiProperty({
    type: Object,
    example: { label: 'Zone 4, Marcory', lat: 5.2939, lng: -3.9862 },
  })
  pickup: unknown;

  @ApiProperty({
    type: Object,
    example: {
      name: 'Riviera 3',
      area: 'Cocody, Abidjan',
      lat: 5.3698,
      lng: -3.9478,
    },
  })
  dropoff: unknown;

  @ApiProperty({ enum: ALL_GOODS_TYPES, example: 'FURNITURE' })
  goods: string;

  @ApiProperty({
    enum: ALL_VEHICLE_CATEGORIES,
    nullable: true,
    required: false,
    example: 'TRUCK_5T',
  })
  vehicle?: string | null;

  @ApiProperty({
    type: Number,
    minimum: 1,
    maximum: 20,
    default: 1,
    required: false,
  })
  trips?: number;

  @ApiProperty({
    type: Number,
    minimum: 0,
    maximum: 10,
    default: 0,
    required: false,
  })
  handlers?: number;

  @ApiProperty({
    type: String,
    format: 'date-time',
    nullable: true,
    required: false,
    example: '2026-12-20T08:00:00.000Z',
  })
  scheduledAt?: string | null;

  @ApiProperty({
    type: String,
    minLength: 10,
    maxLength: 1000,
    example:
      'Déménagement 3 pièces : frigo, armoire, lit, 20 cartons.\n2e étage sans ascenseur.',
  })
  description: string;

  @ApiProperty({
    type: [String],
    required: false,
    description: 'Photos envoyées avant par POST /api/photos (4 au plus).',
  })
  photoIds?: string[];
}

export function toQuoteResponse(row: QuoteRow): QuoteResponse {
  return {
    id: row.id,
    status: row.status,
    pickup: {
      label: row.pickup_label,
      lat: row.pickup_lat,
      lng: row.pickup_lng,
    },
    dropoff: {
      name: row.dropoff_name,
      area: row.dropoff_area,
      lat: row.dropoff_lat,
      lng: row.dropoff_lng,
    },
    goods: row.goods,
    vehicle: row.vehicle,
    trips: row.trips,
    handlers: row.handlers,
    scheduledAt: row.scheduled_at?.toISOString() ?? null,
    description: row.description,
    photoIds: row.photo_ids,
    createdAt: row.created_at.toISOString(),
    updatedAt: row.updated_at.toISOString(),
  };
}

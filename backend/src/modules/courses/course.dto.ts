import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';
import { ALL_GOODS_TYPES } from '../../shared/domain/goods.js';
import { ALL_VEHICLE_CATEGORIES } from '../../shared/domain/vehicle-category.js';
import { CourseStatus } from './course-status.js';
import type { CourseRow } from './courses.repository.js';

/** Texte affiché : espaces en trop retirés, caractères de contrôle refusés. */
const label = (max: number) =>
  z
    .string()
    .transform((v) => v.trim().replace(/\s+/g, ' '))
    .pipe(
      z
        .string()
        .max(max)
        .regex(/^[^\p{Cc}<>]*$/u, 'Caractères non autorisés.'),
    );

export const createCourseSchema = z
  .object({
    offerId: z.uuid(),
    pickupLabel: label(120).pipe(z.string().min(1)),
    destination: z
      .object({
        name: label(120).pipe(z.string().min(1)),
        area: label(120).default(''),
        landmark: label(120).default(''),
      })
      .strict(),
    photoIds: z
      .array(z.uuid())
      .max(4, '4 photos au plus.')
      .refine((ids) => new Set(ids).size === ids.length, 'Photo en double.')
      .default([]),
  })
  .strict();

export type CreateCourseInput = z.output<typeof createCourseSchema>;

export const cancelCourseSchema = z
  .object({ reason: label(200).optional() })
  .strict();

// --- Réponse -------------------------------------------------------------------

export class PlacePoint {
  @ApiProperty({ type: String, example: 'Ma position actuelle' })
  label: string;

  @ApiProperty({ type: Number, example: 5.2939 })
  lat: number;

  @ApiProperty({ type: Number, example: -3.9862 })
  lng: number;
}

export class Dropoff {
  @ApiProperty({ type: String, example: "Port autonome d'Abidjan" })
  name: string;

  @ApiProperty({ type: String, example: 'Vridi, Abidjan' })
  area: string;

  @ApiProperty({
    type: String,
    example: 'Portail 3, à côté de la station',
    description: 'Repère pour le chauffeur (peut être vide).',
  })
  landmark: string;

  @ApiProperty({ type: Number, example: 5.2605 })
  lat: number;

  @ApiProperty({ type: Number, example: -4.002 })
  lng: number;
}

export class CourseResponse {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: '0e6f3a52-4c1b-4d7e-9b8a-2f5c7d1e9a40',
  })
  id: string;

  @ApiProperty({
    enum: CourseStatus,
    example: 'SEARCHING',
    description:
      'SEARCHING : en attente de la confirmation du transporteur choisi. Annulable par le client jusqu’au chargement (LOADED).',
  })
  status: CourseStatus;

  @ApiProperty({
    type: String,
    nullable: true,
    example: 'Koffi Yao',
    description: 'Transporteur choisi ; null pour les anciennes commandes.',
  })
  carrierName: string | null;

  @ApiProperty({ enum: ALL_GOODS_TYPES, nullable: true, example: 'FURNITURE' })
  goods: string | null;

  @ApiProperty({ enum: ALL_VEHICLE_CATEGORIES, example: 'TRUCK_3_5T' })
  vehicle: string;

  @ApiProperty({
    type: Number,
    example: 29000,
    description: 'Prix en FCFA (celui de l’offre choisie), payé au chargement.',
  })
  price: number;

  @ApiProperty({ type: Number, example: 2 })
  handlers: number;

  @ApiProperty({ type: PlacePoint })
  pickup: PlacePoint;

  @ApiProperty({ type: Dropoff })
  dropoff: Dropoff;

  @ApiProperty({ type: Number, example: 7.5 })
  distanceKm: number;

  @ApiProperty({ type: Number, example: 18 })
  durationMin: number;

  @ApiProperty({
    type: String,
    format: 'date-time',
    nullable: true,
    example: null,
    description: 'Chargement programmé ; null : dès que possible.',
  })
  scheduledAt: string | null;

  @ApiProperty({
    type: String,
    example: '4821',
    description:
      'Code à donner au chauffeur à la livraison : il libère le paiement. Visible seulement par le client.',
  })
  deliveryCode: string;

  @ApiProperty({
    type: [String],
    example: ['7b1f0c2e-5a4d-4e8f-9c3b-1d2e3f4a5b6c'],
    description:
      "Photos de la marchandise (GET /api/photos/{id}), dans l'ordre d'envoi ; vide s'il n'y en a pas.",
  })
  photoIds: string[];

  @ApiPropertyOptional({ type: String, nullable: true, example: null })
  cancelReason: string | null;

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-11-17T11:30:00.000Z',
  })
  createdAt: string;

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-11-17T11:30:00.000Z',
  })
  updatedAt: string;
}

export class CourseListResponse {
  @ApiProperty({ type: [CourseResponse] })
  courses: CourseResponse[];
}

export class CreateCourseBody {
  @ApiProperty({
    type: String,
    format: 'uuid',
    description:
      'Offre choisie, obtenue par POST /api/offres (valable 15 min). Le transporteur, le véhicule, le prix et la date viennent d’elle.',
  })
  offerId: string;

  @ApiProperty({
    type: String,
    example: 'Ma position actuelle',
    maxLength: 120,
  })
  pickupLabel: string;

  @ApiProperty({
    type: Object,
    example: {
      name: "Port autonome d'Abidjan",
      area: 'Vridi, Abidjan',
      landmark: 'Portail 3',
    },
    description:
      'Nom, quartier et repère affichés (les coordonnées viennent de la demande).',
  })
  destination: { name: string; area?: string; landmark?: string };

  @ApiPropertyOptional({
    type: [String],
    maxItems: 4,
    example: ['7b1f0c2e-5a4d-4e8f-9c3b-1d2e3f4a5b6c'],
    description:
      'Photos de la marchandise envoyées avant par POST /api/photos (4 au plus).',
  })
  photoIds?: string[];
}

export class CancelCourseBody {
  @ApiPropertyOptional({ type: String, example: 'Plus besoin', maxLength: 200 })
  reason?: string;
}

export function toCourseResponse(row: CourseRow): CourseResponse {
  return {
    id: row.id,
    status: row.status,
    carrierName: row.carrier_name,
    goods: row.goods,
    vehicle: row.vehicle,
    price: row.price,
    handlers: row.handlers,
    pickup: {
      label: row.pickup_label,
      lat: row.pickup_lat,
      lng: row.pickup_lng,
    },
    dropoff: {
      name: row.dropoff_name,
      area: row.dropoff_area,
      landmark: row.dropoff_landmark,
      lat: row.dropoff_lat,
      lng: row.dropoff_lng,
    },
    distanceKm: Math.round(row.distance_m / 100) / 10,
    durationMin: Math.round(row.duration_s / 60),
    scheduledAt: row.scheduled_at?.toISOString() ?? null,
    deliveryCode: row.delivery_code,
    cancelReason: row.cancel_reason,
    photoIds: row.photo_ids,
    createdAt: row.created_at.toISOString(),
    updatedAt: row.updated_at.toISOString(),
  };
}

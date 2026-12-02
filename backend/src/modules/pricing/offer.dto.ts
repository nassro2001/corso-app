import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';
import { ALL_GOODS_TYPES, GoodsType } from '../../shared/domain/goods.js';
import {
  ALL_VEHICLE_CATEGORIES,
  VehicleCategory,
} from '../../shared/domain/vehicle-category.js';

const point = z
  .object({
    lat: z.number().min(-90).max(90),
    lng: z.number().min(-180).max(180),
  })
  .strict();

export const offerRequestSchema = z
  .object({
    from: point,
    to: point,
    goods: z.enum(GoodsType),
    vehicle: z.enum(VehicleCategory),
    handlers: z.number().int().min(0).max(4).default(0),
    scheduledAt: z.iso
      .datetime({ offset: true })
      .nullish()
      .transform((v) => (v ? new Date(v) : null)),
  })
  .strict();

// --- Documentation (OpenAPI / Postman) ---------------------------------------

export class PointBody {
  @ApiProperty({ type: Number, example: 5.2939, description: 'Latitude.' })
  lat: number;

  @ApiProperty({ type: Number, example: -3.9862, description: 'Longitude.' })
  lng: number;
}

export class OfferRequestBody {
  @ApiProperty({ type: PointBody, description: 'Point de chargement.' })
  from: PointBody;

  @ApiProperty({
    type: PointBody,
    example: { lat: 5.2605, lng: -4.002 },
    description: 'Point de livraison.',
  })
  to: PointBody;

  @ApiProperty({
    enum: ALL_GOODS_TYPES,
    example: 'FURNITURE',
    description:
      'Marchandise : meubles, matériaux, vivres, cartons, électroménager, autre.',
  })
  goods: string;

  @ApiProperty({
    enum: ALL_VEHICLE_CATEGORIES,
    example: 'TRUCK_3_5T',
    description:
      'Plus petit véhicule qui convient au poids ; un plus grand peut être proposé.',
  })
  vehicle: string;

  @ApiPropertyOptional({
    type: Number,
    minimum: 0,
    maximum: 4,
    default: 0,
    example: 2,
    description: 'Manutentionnaires demandés.',
  })
  handlers?: number;

  @ApiPropertyOptional({
    type: String,
    format: 'date-time',
    nullable: true,
    example: null,
    description:
      'Chargement programmé (dans les 30 jours) ; absent ou null : dès que possible.',
  })
  scheduledAt?: string | null;
}

export class OfferCarrier {
  @ApiProperty({ type: String, example: 'Koffi Yao' })
  name: string;

  @ApiProperty({
    type: String,
    example: 'Koffi',
    description: 'Nom court, pour les boutons.',
  })
  shortName: string;

  @ApiProperty({
    type: Number,
    nullable: true,
    example: 4.8,
    description: 'Note sur 5 ; null : pas encore noté.',
  })
  rating: number | null;

  @ApiProperty({ type: Number, example: 312, description: 'Courses faites.' })
  trips: number;
}

export class OfferDoc {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: 'b3c1f0e2-7a4d-4f1e-9c2b-5d8e6a1f4c37',
    description: 'À envoyer à POST /api/courses pour commander.',
  })
  id: string;

  @ApiProperty({ type: OfferCarrier })
  carrier: OfferCarrier;

  @ApiProperty({ enum: ALL_VEHICLE_CATEGORIES, example: 'TRUCK_3_5T' })
  vehicle: string;

  @ApiProperty({
    type: Number,
    example: 25,
    description: 'Temps estimé pour arriver au chargement, en minutes.',
  })
  pickupMinutes: number;

  @ApiProperty({
    type: Number,
    example: 23000,
    description: 'FCFA, base et kilomètres.',
  })
  transport: number;

  @ApiProperty({
    type: Number,
    example: 6000,
    description: 'FCFA, pour tous les manutentionnaires demandés.',
  })
  handling: number;

  @ApiProperty({
    type: Number,
    example: 29000,
    description: 'Prix total en FCFA : transport + manutention.',
  })
  price: number;

  @ApiProperty({
    type: Number,
    example: 1000,
    description: 'FCFA par 15 min d’attente, après le temps gratuit.',
  })
  waitingPer15Min: number;
}

export class OfferListResponse {
  @ApiProperty({
    type: String,
    format: 'uuid',
    example: '5f0c9d1e-3b7a-4a52-8e6d-1c2b3a4d5e6f',
  })
  requestId: string;

  @ApiProperty({
    type: String,
    format: 'date-time',
    example: '2026-12-02T15:25:00.000Z',
    description: 'Les offres sont valables 15 minutes.',
  })
  expiresAt: string;

  @ApiProperty({ type: Number, example: 7.5, description: 'Km par la route.' })
  distanceKm: number;

  @ApiProperty({ type: Number, example: 18 })
  durationMin: number;

  @ApiProperty({
    enum: ['google', 'estimation'],
    example: 'google',
    description:
      'google : itinéraire Google Routes ; estimation : calcul local (sans clé Google ou si Google ne répond pas).',
  })
  routeSource: 'google' | 'estimation';

  @ApiProperty({
    type: Number,
    example: 30,
    description: 'Attente gratuite au chargement, en minutes.',
  })
  freeWaitingMinutes: number;

  @ApiProperty({
    type: [OfferDoc],
    description:
      'De la moins chère à la plus chère, une par transporteur. Vide : aucun transporteur disponible.',
  })
  offers: OfferDoc[];
}

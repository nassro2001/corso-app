import { Inject, Injectable } from '@nestjs/common';
import pg from 'pg';
import { PG_POOL } from '../../shared/database/database.module.js';
import type { VehicleCategory } from '../../shared/domain/vehicle-category.js';

/** Transporteur disponible, avec le tarif d'un de ses véhicules. */
export interface AvailableCarrier {
  carrierId: string;
  displayName: string;
  shortName: string;
  rating: number | null;
  trips: number;
  lat: number;
  lng: number;
  vehicle: VehicleCategory;
  baseFare: number;
  perKm: number;
  handlingPerPerson: number;
  waitingPer15Min: number;
}

/** Annuaire des transporteurs : API publique du module pour les offres. */
@Injectable()
export class CarrierDirectory {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  /**
   * Transporteurs vérifiés et disponibles autour d'un point, qui ont l'un des
   * [vehicles] : une ligne par véhicule. Le carré de recherche est large ;
   * l'appelant filtre ensuite sur la vraie distance.
   */
  async available(
    near: { lat: number; lng: number },
    vehicles: VehicleCategory[],
    radiusKm: number,
  ): Promise<AvailableCarrier[]> {
    const dLat = radiusKm / 110;
    const dLng = radiusKm / (110 * Math.cos((near.lat * Math.PI) / 180));
    const { rows } = await this.pool.query<{
      id: string;
      display_name: string;
      short_name: string;
      rating: string | null;
      trips: number;
      lat: number;
      lng: number;
      vehicle: VehicleCategory;
      base_fare: number;
      per_km: number;
      handling_per_person: number;
      waiting_per_15min: number;
    }>(
      `SELECT c.id, c.display_name, c.short_name, c.rating, c.trips, c.lat, c.lng,
              t.vehicle, t.base_fare, t.per_km, t.handling_per_person,
              t.waiting_per_15min
         FROM carriers.carriers c
         JOIN carriers.tariffs t ON t.carrier_id = c.id
        WHERE c.status = 'approved' AND c.available
          AND c.lat BETWEEN $1 AND $2 AND c.lng BETWEEN $3 AND $4
          AND t.vehicle = ANY($5::text[])`,
      [
        near.lat - dLat,
        near.lat + dLat,
        near.lng - dLng,
        near.lng + dLng,
        vehicles,
      ],
    );
    return rows.map((r) => ({
      carrierId: r.id,
      displayName: r.display_name,
      shortName: r.short_name,
      rating: r.rating === null ? null : Number(r.rating),
      trips: r.trips,
      lat: r.lat,
      lng: r.lng,
      vehicle: r.vehicle,
      baseFare: r.base_fare,
      perKm: r.per_km,
      handlingPerPerson: r.handling_per_person,
      waitingPer15Min: r.waiting_per_15min,
    }));
  }
}

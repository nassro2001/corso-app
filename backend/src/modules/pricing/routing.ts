import { Logger } from '@nestjs/common';

export interface LatLng {
  lat: number;
  lng: number;
}

export interface RouteResult {
  distanceKm: number;
  /** Durée avec le trafic du moment. */
  durationMin: number;
  source: 'google' | 'estimation';
  /** Durée sans trafic (Google seulement) : l'écart, ce sont les bouchons. */
  typicalDurationMin?: number;
  /** Tracé de la route, format « encoded polyline » de Google. */
  polyline?: string;
}

export const ROUTE_PROVIDER = Symbol('ROUTE_PROVIDER');

export interface RouteProvider {
  route(from: LatLng, to: LatLng): Promise<RouteResult>;
}

/** Côte d'Ivoire, avec une petite marge : la seule zone desservie. */
export function inIvoryCoast({ lat, lng }: LatLng): boolean {
  return lat >= 4.2 && lat <= 10.8 && lng >= -8.7 && lng <= -2.4;
}

/** Distance à vol d'oiseau, en km. */
export function haversineKm(a: LatLng, b: LatLng): number {
  const rad = (d: number) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.sqrt(h));
}

// Abidjan : routes sinueuses et ponts sur la lagune (≈ × 1,4), et environ
// 3,2 min par km en ville. Mêmes valeurs que l'appli (FakePlaceSearch).
export const ROAD_FACTOR = 1.4;
export const MINUTES_PER_KM = 3.2;

/** Sans clé Google : estimation locale, gratuite. */
export class EstimatedRouteProvider implements RouteProvider {
  async route(from: LatLng, to: LatLng): Promise<RouteResult> {
    const distanceKm = haversineKm(from, to) * ROAD_FACTOR;
    return {
      distanceKm,
      durationMin: Math.max(1, Math.round(distanceKm * MINUTES_PER_KM)),
      source: 'estimation',
    };
  }
}

/**
 * Google Routes API (computeRoutes). Google ne propose pas d'itinéraire
 * poids lourd : trajet en voiture, trafic pris en compte.
 * En cas de panne de Google, on retombe sur l'estimation plutôt que de
 * bloquer la commande.
 */
export class GoogleRoutesProvider implements RouteProvider {
  private readonly logger = new Logger('Google Routes');
  private readonly fallback = new EstimatedRouteProvider();

  constructor(
    private readonly apiKey: string,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  async route(from: LatLng, to: LatLng): Promise<RouteResult> {
    const point = (p: LatLng) => ({
      location: { latLng: { latitude: p.lat, longitude: p.lng } },
    });
    try {
      const response = await this.fetchFn(
        'https://routes.googleapis.com/directions/v2:computeRoutes',
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': this.apiKey,
            // Tracé et durée sans trafic : champs de base, sans surcoût
            // (le trafic sur le tracé, lui, passerait au palier Enterprise).
            'X-Goog-FieldMask':
              'routes.distanceMeters,routes.duration,routes.staticDuration,routes.polyline.encodedPolyline',
          },
          body: JSON.stringify({
            origin: point(from),
            destination: point(to),
            travelMode: 'DRIVE',
            routingPreference: 'TRAFFIC_AWARE',
            languageCode: 'fr-FR',
            regionCode: 'CI',
          }),
          signal: AbortSignal.timeout(8_000),
        },
      );
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const body = (await response.json()) as {
        routes?: {
          distanceMeters?: number;
          duration?: string;
          staticDuration?: string;
          polyline?: { encodedPolyline?: string };
        }[];
      };
      const route = body.routes?.[0];
      if (!route?.distanceMeters) throw new Error('aucun itinéraire');
      const minutes = (d?: string) =>
        Math.max(1, Math.round(parseFloat(d ?? '0') / 60));
      return {
        distanceKm: route.distanceMeters / 1000,
        durationMin: minutes(route.duration),
        source: 'google',
        ...(route.staticDuration
          ? { typicalDurationMin: minutes(route.staticDuration) }
          : {}),
        ...(route.polyline?.encodedPolyline
          ? { polyline: route.polyline.encodedPolyline }
          : {}),
      };
    } catch (error) {
      this.logger.warn(
        `Itinéraire Google indisponible (${(error as Error).message}) : estimation utilisée`,
      );
      return this.fallback.route(from, to);
    }
  }
}

/**
 * Garde les itinéraires 10 min : changer le nombre de manutentionnaires ne
 * refait pas payer un appel à Google.
 */
export class CachedRouteProvider implements RouteProvider {
  private readonly cache = new Map<
    string,
    { at: number; result: RouteResult }
  >();

  constructor(
    private readonly inner: RouteProvider,
    private readonly ttlMs = 10 * 60_000,
    private readonly maxEntries = 1000,
  ) {}

  async route(from: LatLng, to: LatLng): Promise<RouteResult> {
    // ~1 m de précision : deux appels pour le même point partagent l'itinéraire.
    const key = [from.lat, from.lng, to.lat, to.lng]
      .map((v) => v.toFixed(5))
      .join(',');
    const hit = this.cache.get(key);
    if (hit && Date.now() - hit.at < this.ttlMs) return hit.result;
    const result = await this.inner.route(from, to);
    if (this.cache.size >= this.maxEntries) {
      this.cache.delete(this.cache.keys().next().value!);
    }
    this.cache.set(key, { at: Date.now(), result });
    return result;
  }
}

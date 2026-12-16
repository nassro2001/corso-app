import { Logger } from '@nestjs/common';
import type { LatLng } from './routing.js';

export interface PlaceSuggestion {
  id: string;
  /** « Port autonome d'Abidjan » */
  name: string;
  /** « Vridi, Port-Bouët, Abidjan » */
  area: string;
}

export interface PlaceLocation {
  id: string;
  address: string;
  lat: number;
  lng: number;
}

/** Adresse d'un point de la carte (géocodage inverse). */
export interface PlaceAddress {
  /** « Rue des Jardins » ou le quartier si la rue n'a pas de nom */
  name: string;
  /** « Cocody, Abidjan » */
  area: string;
  address: string;
}

export const PLACES_PROVIDER = Symbol('PLACES_PROVIDER');

export interface PlacesProvider {
  /** `false` : pas de clé Google, recherche indisponible. */
  readonly available: boolean;
  search(
    query: string,
    session: string,
    near?: LatLng,
  ): Promise<PlaceSuggestion[]>;
  locate(id: string, session: string): Promise<PlaceLocation | null>;
  /** Adresse la plus proche de [at] ; `null` si Google n'en connaît pas. */
  reverse(at: LatLng): Promise<PlaceAddress | null>;
}

export class PlacesUnavailable extends Error {}

/**
 * Google Places API (New). Les deux appels d'une même recherche partagent un
 * jeton de session : Google facture alors la session, pas chaque frappe.
 * Le détail ne demande que les champs « Essentials » (adresse, position),
 * les moins chers.
 */
export class GooglePlacesProvider implements PlacesProvider {
  readonly available = true;
  private readonly logger = new Logger('Google Places');

  constructor(
    private readonly apiKey: string,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  async search(
    query: string,
    session: string,
    near?: LatLng,
  ): Promise<PlaceSuggestion[]> {
    const response = await this.call(
      'https://places.googleapis.com/v1/places:autocomplete',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          input: query,
          includedRegionCodes: ['ci'],
          languageCode: 'fr',
          sessionToken: session,
          ...(near
            ? {
                locationBias: {
                  circle: {
                    center: { latitude: near.lat, longitude: near.lng },
                    radius: 30_000,
                  },
                },
              }
            : {}),
        }),
      },
    );
    const body = (await response.json()) as {
      suggestions?: {
        placePrediction?: {
          placeId: string;
          text?: { text: string };
          structuredFormat?: {
            mainText?: { text: string };
            secondaryText?: { text: string };
          };
        };
      }[];
    };
    return (body.suggestions ?? [])
      .map((s) => s.placePrediction)
      .filter((p) => p != null)
      .map((p) => ({
        id: p.placeId,
        name: p.structuredFormat?.mainText?.text ?? p.text?.text ?? '',
        area: p.structuredFormat?.secondaryText?.text ?? '',
      }))
      .filter((p) => p.name);
  }

  async locate(id: string, session: string): Promise<PlaceLocation | null> {
    const url = new URL(
      `https://places.googleapis.com/v1/places/${encodeURIComponent(id)}`,
    );
    url.searchParams.set('languageCode', 'fr');
    url.searchParams.set('sessionToken', session);
    const response = await this.call(url.toString(), {
      headers: { 'X-Goog-FieldMask': 'id,formattedAddress,location' },
    });
    const body = (await response.json()) as {
      id?: string;
      formattedAddress?: string;
      location?: { latitude: number; longitude: number };
    };
    if (!body.location) return null;
    return {
      id: body.id ?? id,
      address: body.formattedAddress ?? '',
      lat: body.location.latitude,
      lng: body.location.longitude,
    };
  }

  /**
   * Geocoding API (adresse d'un point). Les codes « plus code » (« 7GXH+2Q »)
   * ne parlent à personne : on prend la première vraie adresse.
   */
  async reverse(at: LatLng): Promise<PlaceAddress | null> {
    const url = new URL('https://maps.googleapis.com/maps/api/geocode/json');
    url.searchParams.set('latlng', `${at.lat},${at.lng}`);
    url.searchParams.set('language', 'fr');
    // Geocoding attend la clé dans l'adresse ; elle n'est jamais journalisée.
    url.searchParams.set('key', this.apiKey);
    const response = await this.call(url.toString(), {});
    const body = (await response.json()) as {
      status?: string;
      results?: {
        formatted_address?: string;
        types?: string[];
        address_components?: {
          long_name: string;
          types: string[];
        }[];
      }[];
    };
    if (body.status && !['OK', 'ZERO_RESULTS'].includes(body.status)) {
      this.logger.warn(`Google Geocoding : ${body.status}`);
      throw new PlacesUnavailable();
    }
    // Un lieu sans adresse est souvent nommé par son plus code
    // (« 8XPF+G8R, Abidjan ») : on passe aussi.
    const plusCode = /^[23456789CFGHJMPQRVWX]{4,8}\+[23456789CFGHJMPQRVWX]*/;
    const result = (body.results ?? []).find(
      (r) =>
        r.formatted_address &&
        !r.types?.includes('plus_code') &&
        !plusCode.test(r.formatted_address),
    );
    if (!result) return null;
    const parts = result.address_components ?? [];
    const part = (...types: string[]) =>
      parts.find((p) => types.some((t) => p.types.includes(t)))?.long_name;
    const street = part('route');
    const number = part('street_number');
    const district = part('neighborhood', 'sublocality', 'sublocality_level_1');
    const city = part('locality', 'administrative_area_level_2');
    const name =
      (street && (number ? `${number} ${street}` : street)) ??
      district ??
      result.formatted_address!.split(',')[0].trim();
    const area = [district, city]
      .filter((p, i, all) => p && p !== name && all.indexOf(p) === i)
      .join(', ');
    return { name, area, address: result.formatted_address! };
  }

  private async call(url: string, init: RequestInit): Promise<Response> {
    let response: Response;
    try {
      response = await this.fetchFn(url, {
        ...init,
        headers: {
          ...(init.headers as Record<string, string>),
          'X-Goog-Api-Key': this.apiKey,
        },
        signal: AbortSignal.timeout(8_000),
      });
    } catch (error) {
      this.logger.warn(
        `Google Places injoignable : ${(error as Error).message}`,
      );
      throw new PlacesUnavailable();
    }
    if (!response.ok) {
      this.logger.warn(`Google Places : HTTP ${response.status}`);
      throw new PlacesUnavailable();
    }
    return response;
  }
}

/** Sans clé Google : la recherche est indisponible (l'appli le dit). */
export class NoPlacesProvider implements PlacesProvider {
  readonly available = false;
  async search(): Promise<PlaceSuggestion[]> {
    throw new PlacesUnavailable();
  }
  async locate(): Promise<PlaceLocation | null> {
    throw new PlacesUnavailable();
  }
  async reverse(): Promise<PlaceAddress | null> {
    throw new PlacesUnavailable();
  }
}

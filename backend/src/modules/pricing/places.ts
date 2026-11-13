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
}

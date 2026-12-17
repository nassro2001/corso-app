import {
  CachedRouteProvider,
  EstimatedRouteProvider,
  GoogleRoutesProvider,
  haversineKm,
  inIvoryCoast,
  type RouteProvider,
} from './routing.js';

const zone4 = { lat: 5.2939, lng: -3.9862 };
const plateau = { lat: 5.325, lng: -4.019 };

describe('routing', () => {
  it('measures straight-line distance', () => {
    // Zone 4 → Plateau : environ 5 km à vol d'oiseau.
    expect(haversineKm(zone4, plateau)).toBeGreaterThan(4.5);
    expect(haversineKm(zone4, plateau)).toBeLessThan(5.5);
  });

  it("only serves Côte d'Ivoire", () => {
    expect(inIvoryCoast(zone4)).toBe(true);
    expect(inIvoryCoast({ lat: 6.8277, lng: -5.2893 })).toBe(true); // Yamoussoukro
    expect(inIvoryCoast({ lat: 5.6037, lng: -0.187 })).toBe(false); // Accra
    expect(inIvoryCoast({ lat: 48.85, lng: 2.35 })).toBe(false);
  });

  it('estimates road distance and city duration without Google', async () => {
    const r = await new EstimatedRouteProvider().route(zone4, plateau);
    expect(r.source).toBe('estimation');
    expect(r.distanceKm).toBeCloseTo(haversineKm(zone4, plateau) * 1.4, 5);
    expect(r.durationMin).toBe(Math.round(r.distanceKm * 3.2));
  });

  it('reads distance and duration from Google Routes', async () => {
    const calls: RequestInit[] = [];
    const fetchFn = (async (_url: string, init: RequestInit) => {
      calls.push(init);
      return new Response(
        JSON.stringify({
          routes: [
            {
              distanceMeters: 14_230,
              duration: '2712s',
              staticDuration: '1980s',
              polyline: { encodedPolyline: '_p~iF~ps|U_ulLnnqC' },
            },
          ],
        }),
      );
    }) as unknown as typeof fetch;
    const r = await new GoogleRoutesProvider('cle-test', fetchFn).route(
      zone4,
      plateau,
    );
    expect(r).toEqual({
      distanceKm: 14.23,
      durationMin: 45,
      typicalDurationMin: 33,
      polyline: '_p~iF~ps|U_ulLnnqC',
      source: 'google',
    });
    const headers = calls[0].headers as Record<string, string>;
    expect(headers['X-Goog-Api-Key']).toBe('cle-test');
    // Pas de trafic sur le tracé : il ferait passer l'appel en Enterprise.
    expect(headers['X-Goog-FieldMask']).toBe(
      'routes.distanceMeters,routes.duration,routes.staticDuration,routes.polyline.encodedPolyline',
    );
    expect(calls[0].body as string).not.toContain('extraComputations');
  });

  it('falls back to the estimate when Google fails', async () => {
    const fetchFn = (async () =>
      new Response('{}', { status: 403 })) as unknown as typeof fetch;
    const r = await new GoogleRoutesProvider('cle', fetchFn).route(
      zone4,
      plateau,
    );
    expect(r.source).toBe('estimation');
  });

  it('caches routes so changing handlers does not call Google again', async () => {
    let calls = 0;
    const inner: RouteProvider = {
      route: async () => {
        calls++;
        return { distanceKm: 10, durationMin: 32, source: 'google' };
      },
    };
    const cached = new CachedRouteProvider(inner);
    await cached.route(zone4, plateau);
    await cached.route({ ...zone4 }, { ...plateau });
    expect(calls).toBe(1);
    await cached.route(zone4, { lat: 5.36, lng: -4.023 });
    expect(calls).toBe(2);
  });
});

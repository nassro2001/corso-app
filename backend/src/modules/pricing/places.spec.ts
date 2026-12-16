import { GooglePlacesProvider, PlacesUnavailable } from './places.js';

describe('GooglePlacesProvider', () => {
  it('maps autocomplete suggestions, restricted to Côte d’Ivoire', async () => {
    const bodies: Record<string, unknown>[] = [];
    const fetchFn = (async (_url: string, init: RequestInit) => {
      bodies.push(JSON.parse(init.body as string));
      return new Response(
        JSON.stringify({
          suggestions: [
            {
              placePrediction: {
                placeId: 'ChIJ_port_abidjan_01',
                structuredFormat: {
                  mainText: { text: "Port autonome d'Abidjan" },
                  secondaryText: { text: 'Vridi, Abidjan' },
                },
              },
            },
            { queryPrediction: { text: { text: 'port' } } },
          ],
        }),
      );
    }) as unknown as typeof fetch;

    const found = await new GooglePlacesProvider('cle', fetchFn).search(
      'port',
      'session-123',
      { lat: 5.29, lng: -3.98 },
    );
    expect(found).toEqual([
      {
        id: 'ChIJ_port_abidjan_01',
        name: "Port autonome d'Abidjan",
        area: 'Vridi, Abidjan',
      },
    ]);
    expect(bodies[0]).toMatchObject({
      input: 'port',
      includedRegionCodes: ['ci'],
      sessionToken: 'session-123',
    });
  });

  it('asks only for the cheap fields when locating a place', async () => {
    let headers: Record<string, string> = {};
    let url = '';
    const fetchFn = (async (u: string, init: RequestInit) => {
      url = u;
      headers = init.headers as Record<string, string>;
      return new Response(
        JSON.stringify({
          id: 'ChIJ_port_abidjan_01',
          formattedAddress: 'Vridi, Abidjan',
          location: { latitude: 5.26, longitude: -4.0 },
        }),
      );
    }) as unknown as typeof fetch;
    const place = await new GooglePlacesProvider('cle', fetchFn).locate(
      'ChIJ_port_abidjan_01',
      'session-123',
    );
    expect(place).toEqual({
      id: 'ChIJ_port_abidjan_01',
      address: 'Vridi, Abidjan',
      lat: 5.26,
      lng: -4.0,
    });
    expect(headers['X-Goog-FieldMask']).toBe('id,formattedAddress,location');
    expect(url).toContain('sessionToken=session-123');
  });

  it('reports Google failures as unavailable', async () => {
    const fetchFn = (async () =>
      new Response('{}', { status: 500 })) as unknown as typeof fetch;
    await expect(
      new GooglePlacesProvider('cle', fetchFn).search('port', 'session-123'),
    ).rejects.toBeInstanceOf(PlacesUnavailable);
  });

  it('names a map point by its street, skipping plus codes', async () => {
    let url = '';
    const fetchFn = (async (u: string) => {
      url = u;
      return new Response(
        JSON.stringify({
          status: 'OK',
          results: [
            {
              formatted_address: '8FJ2+WQ Abidjan',
              types: ['plus_code'],
              address_components: [],
            },
            {
              // Réponse réelle d'Abidjan : un lieu nommé par son plus code.
              formatted_address: "8XPF+G8R, Abidjan, Côte d'Ivoire",
              types: ['establishment', 'point_of_interest'],
              address_components: [],
            },
            {
              formatted_address: "Rue des Jardins, Abidjan, Côte d'Ivoire",
              types: ['route'],
              address_components: [
                { long_name: 'Rue des Jardins', types: ['route'] },
                { long_name: 'Cocody', types: ['sublocality', 'political'] },
                { long_name: 'Abidjan', types: ['locality', 'political'] },
              ],
            },
          ],
        }),
      );
    }) as unknown as typeof fetch;
    const found = await new GooglePlacesProvider('cle', fetchFn).reverse({
      lat: 5.3364,
      lng: -4.0267,
    });
    expect(found).toEqual({
      name: 'Rue des Jardins',
      area: 'Cocody, Abidjan',
      address: "Rue des Jardins, Abidjan, Côte d'Ivoire",
    });
    expect(url).toContain('latlng=5.3364%2C-4.0267');
    expect(url).toContain('language=fr');
  });

  it('falls back to the district, and to nothing', async () => {
    const reply = (body: unknown) =>
      (async () =>
        new Response(JSON.stringify(body))) as unknown as typeof fetch;
    const district = await new GooglePlacesProvider(
      'cle',
      reply({
        status: 'OK',
        results: [
          {
            formatted_address: "Treichville, Abidjan, Côte d'Ivoire",
            types: ['sublocality'],
            address_components: [
              { long_name: 'Treichville', types: ['sublocality'] },
              { long_name: 'Abidjan', types: ['locality'] },
            ],
          },
        ],
      }),
    ).reverse({ lat: 5.29, lng: -4.0 });
    expect(district).toMatchObject({ name: 'Treichville', area: 'Abidjan' });

    const none = await new GooglePlacesProvider(
      'cle',
      reply({ status: 'ZERO_RESULTS', results: [] }),
    ).reverse({ lat: 5.29, lng: -4.0 });
    expect(none).toBeNull();

    await expect(
      new GooglePlacesProvider(
        'cle',
        reply({ status: 'REQUEST_DENIED' }),
      ).reverse({ lat: 5.29, lng: -4.0 }),
    ).rejects.toBeInstanceOf(PlacesUnavailable);
  });
});

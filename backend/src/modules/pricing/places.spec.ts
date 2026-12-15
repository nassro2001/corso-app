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
});

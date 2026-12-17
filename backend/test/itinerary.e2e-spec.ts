import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { ROUTE_PROVIDER } from './../src/modules/pricing/routing.js';

// Itinéraire (GET /api/itineraire). Fichier séparé :
// application neuve, donc limites par adresse IP remises à zéro.
describe('Itinéraire (e2e)', () => {
  let app: INestApplication<App>;
  const sms: { to: string; text: string }[] = [];

  const api = () => request(app.getHttpServer());
  // Un numéro neuf par test : les limites par numéro ne se gênent pas.
  const newPhone = () =>
    `07${Math.floor(Math.random() * 1e8)
      .toString()
      .padStart(8, '0')}`;
  const lastCode = () => /(\d{6})/.exec(sms.at(-1)!.text)![1];

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(SMS_SENDER)
      .useValue({
        send: async (to: string, text: string) => sms.push({ to, text }),
      })
      // Faux Google : trajet réel au départ de la Zone 4, estimation sinon.
      .overrideProvider(ROUTE_PROVIDER)
      .useValue({
        route: async (from: { lat: number }) =>
          from.lat === 5.2939
            ? {
                distanceKm: 14.234,
                durationMin: 45,
                typicalDurationMin: 33,
                polyline: '_p~iF~ps|U_ulLnnqC',
                source: 'google',
              }
            : { distanceKm: 3.04, durationMin: 10, source: 'estimation' },
      })
      .compile();
    app = moduleRef.createNestApplication();
    configureHttp(app);
    await app.init();
  });

  afterAll(async () => {
    await app.close();
  });

  async function login(phone: string) {
    await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: phone })
      .expect(202);
    const res = await api()
      .post('/api/auth/otp/verification')
      .send({
        channel: 'sms',
        destination: phone,
        code: lastCode(),
        deviceName: 'Test',
      })
      .expect(200);
    return res.body as {
      accessToken: string;
      refreshToken: string;
      isNewUser: boolean;
      user: { id: string; phone: string };
    };
  }

  const get = (auth: string | null, query: Record<string, unknown>) => {
    const req = api().get('/api/itineraire').query(query);
    return auth ? req.set('Authorization', auth) : req;
  };
  const zone4 = { fromLat: 5.2939, fromLng: -3.9862 };
  const port = { toLat: 5.2605, toLng: -4.002 };

  it('returns the real route with traffic delay and polyline', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const res = await get(auth, { ...zone4, ...port }).expect(200);
    expect(res.body).toEqual({
      distanceKm: 14.2,
      durationMin: 45,
      trafficDelayMin: 12,
      polyline: '_p~iF~ps|U_ulLnnqC',
      source: 'google',
    });
  });

  it('falls back to an estimate without a polyline', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const res = await get(auth, {
      fromLat: 5.3,
      fromLng: -4.0,
      ...port,
    }).expect(200);
    expect(res.body).toEqual({
      distanceKm: 3,
      durationMin: 10,
      trafficDelayMin: null,
      polyline: null,
      source: 'estimation',
    });
  });

  it('refuses bad or foreign points and anonymous calls', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const abroad = await get(auth, {
      ...zone4,
      toLat: 5.6037,
      toLng: -0.187,
    }).expect(400);
    expect(abroad.body.error).toBe('HORS_ZONE');
    const bad = await get(auth, { ...zone4, toLat: 'nord' }).expect(400);
    expect(bad.body.error).toBe('REQUETE_INVALIDE');
    await get(null, { ...zone4, ...port }).expect(401);
  });
});

import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import {
  PLACES_PROVIDER,
  PlacesUnavailable,
} from './../src/modules/pricing/places.js';

// Recherche d'adresse (GET /api/lieux), Google remplacé par un faux. Fichier séparé :
// application neuve, donc limites par adresse IP remises à zéro.
describe('Recherche d’adresse (e2e)', () => {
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
      .overrideProvider(PLACES_PROVIDER)
      .useValue(fakePlaces)
      .overrideProvider(SMS_SENDER)
      .useValue({
        send: async (to: string, text: string) => sms.push({ to, text }),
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

  it('relays the search and the location of a place', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const found = await api()
      .get('/api/lieux')
      .query({ q: 'port', session: 'session-abc123', lat: 5.29, lng: -3.98 })
      .set('Authorization', auth)
      .expect(200);
    expect(found.body.suggestions[0].name).toBe("Port autonome d'Abidjan");
    expect(fakePlaces.lastNear).toEqual({ lat: 5.29, lng: -3.98 });

    const place = await api()
      .get(`/api/lieux/${found.body.suggestions[0].id}`)
      .query({ session: 'session-abc123' })
      .set('Authorization', auth)
      .expect(200);
    expect(place.body).toMatchObject({ lat: 5.2605, lng: -4.002 });
  });

  it('refuses bad input, places abroad and anonymous calls', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    await api()
      .get('/api/lieux')
      .query({ q: 'p', session: 'session-abc123' })
      .set('Authorization', auth)
      .expect(400);
    await api()
      .get('/api/lieux')
      .query({ q: 'port', session: 'x' })
      .set('Authorization', auth)
      .expect(400);
    const abroad = await api()
      .get('/api/lieux/ChIJ_accra_ghana_01')
      .query({ session: 'session-abc123' })
      .set('Authorization', auth)
      .expect(400);
    expect(abroad.body.error).toBe('HORS_ZONE');
    await api()
      .get('/api/lieux')
      .query({ q: 'port', session: 'session-abc123' })
      .expect(401);
  });

  it('names a point chosen on the map', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const found = await api()
      .get('/api/lieux/adresse')
      .query({ lat: 5.3364, lng: -4.0267 })
      .set('Authorization', auth)
      .expect(200);
    expect(found.body).toEqual({
      name: 'Rue des Jardins',
      area: 'Cocody, Abidjan',
      address: "Rue des Jardins, Abidjan, Côte d'Ivoire",
      lat: 5.3364,
      lng: -4.0267,
    });

    const abroad = await api()
      .get('/api/lieux/adresse')
      .query({ lat: 5.6037, lng: -0.187 })
      .set('Authorization', auth)
      .expect(400);
    expect(abroad.body.error).toBe('HORS_ZONE');
    const nowhere = await api()
      .get('/api/lieux/adresse')
      .query({ lat: 4.5, lng: -5.0 })
      .set('Authorization', auth)
      .expect(404);
    expect(nowhere.body.error).toBe('ADRESSE_INTROUVABLE');
    await api()
      .get('/api/lieux/adresse')
      .query({ lat: 'nord' })
      .set('Authorization', auth)
      .expect(400);
    await api()
      .get('/api/lieux/adresse')
      .query({ lat: 5.3364, lng: -4.0267 })
      .expect(401);
  });

  it('says when the search is unavailable', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    fakePlaces.down = true;
    const res = await api()
      .get('/api/lieux')
      .query({ q: 'port', session: 'session-abc123' })
      .set('Authorization', auth)
      .expect(503);
    expect(res.body.error).toBe('RECHERCHE_INDISPONIBLE');
    fakePlaces.down = false;
  });
});

const fakePlaces = {
  available: true,
  down: false,
  lastNear: undefined as unknown,
  async search(_q: string, _s: string, near?: unknown) {
    if (this.down) throw new PlacesUnavailable();
    this.lastNear = near;
    return [
      {
        id: 'ChIJ_port_abidjan_01',
        name: "Port autonome d'Abidjan",
        area: 'Vridi, Abidjan',
      },
    ];
  },
  async locate(id: string) {
    if (this.down) throw new PlacesUnavailable();
    return id.includes('accra')
      ? { id, address: 'Accra, Ghana', lat: 5.6037, lng: -0.187 }
      : { id, address: 'Vridi, Abidjan', lat: 5.2605, lng: -4.002 };
  },
  async reverse(at: { lat: number }) {
    if (this.down) throw new PlacesUnavailable();
    // En mer, au large : rien.
    return at.lat < 5
      ? null
      : {
          name: 'Rue des Jardins',
          area: 'Cocody, Abidjan',
          address: "Rue des Jardins, Abidjan, Côte d'Ivoire",
        };
  },
};

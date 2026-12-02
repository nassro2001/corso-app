import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import pg from 'pg';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';

// Offres (POST /api/offres) contre la vraie base. Fichier séparé :
// application neuve, donc limites par adresse IP remises à zéro.
describe('Offres des transporteurs (e2e)', () => {
  let app: INestApplication<App>;
  let pool: pg.Pool;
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
      .compile();
    app = moduleRef.createNestApplication();
    configureHttp(app);
    await app.init();
    pool = app.get(PG_POOL);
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

  // Autour de Bouaké : jamais mélangés aux transporteurs fictifs d'Abidjan
  // (npm run db:seed:dev). Supprimés à la fin.
  const from = { lat: 7.69, lng: -5.03 };
  const to = { lat: 7.73, lng: -5.01 };
  const created: string[] = [];

  async function carrier(
    name: string,
    tariffs: [string, number, number, number, number][],
    over: { status?: string; available?: boolean; lat?: number } = {},
  ): Promise<string> {
    const { rows } = await pool.query(
      `INSERT INTO carriers.carriers
         (display_name, short_name, status, available, lat, lng, rating, trips)
       VALUES ($1, $1, $2, $3, $4, $5, 4.5, 10) RETURNING id`,
      [
        name,
        over.status ?? 'approved',
        over.available ?? true,
        over.lat ?? from.lat,
        from.lng,
      ],
    );
    const id = rows[0].id as string;
    created.push(id);
    for (const t of tariffs) {
      await pool.query(
        'INSERT INTO carriers.tariffs VALUES ($1, $2, $3, $4, $5, $6)',
        [id, ...t],
      );
    }
    return id;
  }

  afterEach(async () => {
    await pool.query(
      'DELETE FROM carriers.carriers WHERE id = ANY($1::uuid[])',
      [created.splice(0)],
    );
  });

  const ask = (auth: string, over: object = {}) =>
    api()
      .post('/api/offres')
      .set('Authorization', auth)
      .send({
        from,
        to,
        goods: 'FURNITURE',
        vehicle: 'TRUCK_3_5T',
        handlers: 2,
        ...over,
      });

  it('compares carriers at their own prices, cheapest first', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    await carrier('Cher', [['TRUCK_5T', 30000, 1000, 3000, 1500]]);
    await carrier('Petit', [['PICKUP', 1000, 100, 1000, 500]]);
    await carrier('Juste', [['TRUCK_3_5T', 10000, 1000, 2500, 1000]]);
    await carrier('Pas vérifié', [['TRUCK_3_5T', 1, 1, 0, 0]], {
      status: 'pending',
    });
    await carrier('Occupé', [['TRUCK_3_5T', 1, 1, 0, 0]], { available: false });
    await carrier('Trop loin', [['TRUCK_3_5T', 1, 1, 0, 0]], { lat: 9.4 });

    const res = await ask(auth).expect(200);
    expect(res.body.routeSource).toBe('estimation');
    expect(res.body.freeWaitingMinutes).toBe(30);
    // Le pick-up est trop petit ; les trois autres ne doivent pas apparaître.
    expect(
      res.body.offers.map((o: { carrier: { name: string } }) => o.carrier.name),
    ).toEqual(['Juste', 'Cher']);

    const best = res.body.offers[0];
    expect(best.handling).toBe(5000);
    expect(best.price).toBe(
      Math.ceil((10000 + res.body.distanceKm * 1000 + 5000) / 500) * 500,
    );
    expect(best.transport + best.handling).toBe(best.price);
    // Ni commission, ni position, ni identifiant de transporteur.
    expect(JSON.stringify(res.body)).not.toMatch(/commission|"lat"|carrierId/);

    const { rows } = await pool.query(
      'SELECT commission FROM pricing.offers WHERE id = $1',
      [best.id],
    );
    // Commission de lancement : 10 % (synthèse du gérant, décembre 2026).
    expect(rows[0].commission).toBe(Math.round(best.price * 0.1));
  });

  it('answers with an empty list when nobody is available', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const res = await ask(auth).expect(200);
    expect(res.body.offers).toEqual([]);
  });

  it('refuses bad input, places abroad and anonymous calls', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const abroad = await ask(auth, { to: { lat: 5.6037, lng: -0.187 } }).expect(
      400,
    );
    expect(abroad.body.error).toBe('HORS_ZONE');
    const far = await ask(auth, {
      scheduledAt: new Date(Date.now() + 40 * 24 * 3600_000).toISOString(),
    }).expect(400);
    expect(far.body.error).toBe('DATE_INVALIDE');
    for (const over of [
      { goods: 'DRAGON' },
      { vehicle: 'FUSEE' },
      { handlers: 5 },
      { price: 100 },
      { from: { lat: '7.69', lng: -5.03 } },
    ]) {
      const res = await ask(auth, over).expect(400);
      expect(res.body.error).toBe('REQUETE_INVALIDE');
    }
    await api().post('/api/offres').send({}).expect(401);
  });
});

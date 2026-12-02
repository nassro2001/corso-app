import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import pg from 'pg';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';

// Devis (POST /api/devis) contre la vraie base. Fichier séparé :
// application neuve, donc limites par adresse IP remises à zéro.
describe('Devis à prix fixe (e2e)', () => {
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

  const zone4 = { lat: 5.2939, lng: -3.9862 };
  const vridi = { lat: 5.2605, lng: -4.002 };

  it('quotes a fixed price for every vehicle and stores the quote', async () => {
    const session = await login(newPhone());
    const res = await api()
      .post('/api/devis')
      .set('Authorization', `Bearer ${session.accessToken}`)
      .send({ from: zone4, to: vridi, handlers: 2 })
      .expect(200);

    expect(res.body.routeSource).toBe('estimation');
    expect(res.body.handlers).toBe(2);
    expect(
      res.body.options.map((o: { category: string }) => o.category),
    ).toEqual([
      'TRICYCLE',
      'PICKUP',
      'VAN',
      'TRUCK_3_5T',
      'TRUCK_5T',
      'TRUCK_10T',
    ]);
    const prices = res.body.options.map((o: { price: number }) => o.price);
    // Du plus petit au plus grand véhicule, arrondis au palier de 500 FCFA.
    expect([...prices].sort((a, b) => a - b)).toEqual(prices);
    for (const p of prices) expect(p % 500).toBe(0);
    // Pas de commission envoyée à l'appli.
    expect(JSON.stringify(res.body)).not.toContain('commission');

    const truck = res.body.options.find(
      (o: { category: string }) => o.category === 'TRUCK_3_5T',
    ).price;
    // 12 000 + km × 1 860 + 2 × 3 000, arrondi au palier supérieur.
    expect(truck).toBe(
      Math.ceil((12000 + res.body.distanceKm * 1860 + 6000) / 500) * 500,
    );

    const { rows } = await pool.query(
      'SELECT user_id, handlers, prices, expires_at > now() AS valid FROM pricing.quotes WHERE id = $1',
      [res.body.id],
    );
    expect(rows[0].user_id).toBe(session.user.id);
    expect(rows[0].valid).toBe(true);
    expect(rows[0].prices.TRUCK_3_5T.price).toBe(truck);
    // Commission de lancement : 10 % (synthèse du gérant, décembre 2026).
    expect(rows[0].prices.TRUCK_3_5T.commission).toBe(Math.round(truck * 0.1));
  });

  it('refuses points outside Côte d’Ivoire and invalid input', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const post = (body: object) =>
      api().post('/api/devis').set('Authorization', auth).send(body);

    const outside = await post({
      from: zone4,
      to: { lat: 5.6037, lng: -0.187 },
    }).expect(400);
    expect(outside.body.error).toBe('HORS_ZONE');
    for (const body of [
      { from: zone4 },
      { from: zone4, to: vridi, handlers: 5 },
      { from: zone4, to: vridi, price: 100 },
      { from: { lat: '5.29', lng: -3.98 }, to: vridi },
    ]) {
      const res = await post(body).expect(400);
      expect(res.body.error).toBe('REQUETE_INVALIDE');
    }
  });

  it('requires a session', async () => {
    await api().post('/api/devis').send({ from: zone4, to: vridi }).expect(401);
  });
});

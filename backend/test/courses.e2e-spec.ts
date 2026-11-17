import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import pg from 'pg';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';

// Commandes (POST/GET /api/courses) contre la vraie base. Fichier séparé :
// application neuve, donc limites par adresse IP remises à zéro.
describe('Commandes (e2e)', () => {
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
  const destination = {
    name: "Port autonome d'Abidjan",
    area: 'Vridi, Abidjan',
    landmark: '  Portail   3 ',
  };

  async function quote(auth: string, handlers = 1) {
    const res = await api()
      .post('/api/devis')
      .set('Authorization', auth)
      .send({ from: zone4, to: vridi, handlers })
      .expect(200);
    return res.body as {
      id: string;
      options: { category: string; price: number }[];
    };
  }

  function order(auth: string, body: object) {
    return api().post('/api/courses').set('Authorization', auth).send(body);
  }

  it('orders at the quoted price, without payment, then lists it', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const q = await quote(auth);
    const price = q.options.find((o) => o.category === 'TRUCK_3_5T')!.price;

    const res = await order(auth, {
      quoteId: q.id,
      vehicle: 'TRUCK_3_5T',
      pickupLabel: 'Ma position actuelle',
      destination,
    }).expect(201);
    expect(res.body).toMatchObject({
      status: 'SEARCHING',
      vehicle: 'TRUCK_3_5T',
      price,
      handlers: 1,
      pickup: { label: 'Ma position actuelle', ...zone4 },
      dropoff: { name: destination.name, landmark: 'Portail 3', ...vridi },
      scheduledAt: null,
    });
    expect(res.body.deliveryCode).toMatch(/^\d{4}$/);
    expect(JSON.stringify(res.body)).not.toContain('commission');

    // Même devis renvoyé (double appui) : même commande, pas de doublon.
    const again = await order(auth, {
      quoteId: q.id,
      vehicle: 'TRUCK_3_5T',
      pickupLabel: 'Ma position actuelle',
      destination,
    }).expect(201);
    expect(again.body.id).toBe(res.body.id);

    const list = await api()
      .get('/api/courses')
      .set('Authorization', auth)
      .expect(200);
    expect(list.body.courses).toHaveLength(1);
    await api()
      .get(`/api/courses/${res.body.id}`)
      .set('Authorization', auth)
      .expect(200);

    const history = await pool.query(
      'SELECT status FROM courses.status_history WHERE course_id = $1 ORDER BY id',
      [res.body.id],
    );
    expect(history.rows.map((r) => r.status)).toEqual(['CREATED', 'SEARCHING']);
  });

  it('refuses another client’s quote or course, and bad input', async () => {
    const awa = `Bearer ${(await login(newPhone())).accessToken}`;
    const koffi = `Bearer ${(await login(newPhone())).accessToken}`;
    const q = await quote(awa);
    const base = {
      quoteId: q.id,
      vehicle: 'VAN',
      pickupLabel: 'Zone 4',
      destination,
    };

    const stolen = await order(koffi, base).expect(404);
    expect(stolen.body.error).toBe('DEVIS_INTROUVABLE');

    const mine = await order(awa, base).expect(201);
    await api()
      .get(`/api/courses/${mine.body.id}`)
      .set('Authorization', koffi)
      .expect(404);
    await api()
      .get('/api/courses/pas-un-uuid')
      .set('Authorization', awa)
      .expect(404);

    // Le même devis pour un autre véhicule : refusé.
    const other = await order(awa, { ...base, vehicle: 'TRUCK_10T' }).expect(
      409,
    );
    expect(other.body.error).toBe('DEVIS_DEJA_UTILISE');

    const q2 = await quote(awa);
    for (const body of [
      { ...base, quoteId: q2.id, price: 100 },
      { ...base, quoteId: q2.id, vehicle: 'FUSEE' },
      { ...base, quoteId: q2.id, destination: { name: '' } },
      { ...base, quoteId: q2.id, pickupLabel: '<script>' },
    ]) {
      const res = await order(awa, body).expect(400);
      expect(res.body.error).toBe('REQUETE_INVALIDE');
    }
    const far = await order(awa, {
      ...base,
      quoteId: q2.id,
      scheduledAt: new Date(Date.now() + 40 * 24 * 3600_000).toISOString(),
    }).expect(400);
    expect(far.body.error).toBe('DATE_INVALIDE');
  });

  it('refuses an expired quote', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const q = await quote(auth);
    await pool.query(
      "UPDATE pricing.quotes SET expires_at = now() - interval '1 second' WHERE id = $1",
      [q.id],
    );
    const res = await order(auth, {
      quoteId: q.id,
      vehicle: 'PICKUP',
      pickupLabel: 'Zone 4',
      destination,
    }).expect(410);
    expect(res.body.error).toBe('DEVIS_EXPIRE');
  });

  it('cancels until loading, never after', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const q = await quote(auth);
    const course = await order(auth, {
      quoteId: q.id,
      vehicle: 'PICKUP',
      pickupLabel: 'Zone 4',
      destination,
      scheduledAt: new Date(Date.now() + 24 * 3600_000).toISOString(),
    }).expect(201);
    expect(course.body.scheduledAt).not.toBeNull();

    const cancelled = await api()
      .post(`/api/courses/${course.body.id}/annulation`)
      .set('Authorization', auth)
      .send({ reason: 'Plus besoin' })
      .expect(200);
    expect(cancelled.body).toMatchObject({
      status: 'CANCELLED',
      cancelReason: 'Plus besoin',
    });
    const twice = await api()
      .post(`/api/courses/${course.body.id}/annulation`)
      .set('Authorization', auth)
      .expect(409);
    expect(twice.body.error).toBe('ANNULATION_IMPOSSIBLE');

    // Marchandise chargée : plus d'annulation possible.
    const q2 = await quote(auth);
    const loaded = await order(auth, {
      quoteId: q2.id,
      vehicle: 'PICKUP',
      pickupLabel: 'Zone 4',
      destination,
    }).expect(201);
    await pool.query(
      "UPDATE courses.courses SET status = 'LOADED' WHERE id = $1",
      [loaded.body.id],
    );
    await api()
      .post(`/api/courses/${loaded.body.id}/annulation`)
      .set('Authorization', auth)
      .expect(409);
  });

  it('requires a session', async () => {
    await api().get('/api/courses').expect(401);
  });
});

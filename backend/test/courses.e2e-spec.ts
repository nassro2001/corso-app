import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import pg from 'pg';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';

// Commandes (/api/courses) contre la vraie base. Fichier séparé :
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

  const destination = {
    name: 'Gare de Bouaké',
    area: 'Commerce',
    landmark: '  Portail   3 ',
  };

  type Offer = { id: string; price: number; vehicle: string };
  async function offers(auth: string, over: object = {}): Promise<Offer[]> {
    return (await ask(auth, over).expect(200)).body.offers;
  }
  const order = (auth: string, offerId: string, over: object = {}) =>
    api()
      .post('/api/courses')
      .set('Authorization', auth)
      .send({
        offerId,
        pickupLabel: 'Ma position actuelle',
        destination,
        ...over,
      });

  beforeEach(async () => {
    await carrier('Koffi Test', [['TRUCK_3_5T', 10000, 1000, 2500, 1000]]);
    await carrier('Awa Test', [['TRUCK_5T', 20000, 1500, 2500, 1000]]);
  });

  it('orders the chosen offer, without payment, then lists it', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const when = new Date(Date.now() + 24 * 3600_000).toISOString();
    const [, second] = await offers(auth, { scheduledAt: when });

    const res = await order(auth, second.id).expect(201);
    // Tout vient de l'offre : transporteur, véhicule, prix, date.
    expect(res.body).toMatchObject({
      status: 'SEARCHING',
      carrierName: 'Awa Test',
      vehicle: 'TRUCK_5T',
      goods: 'FURNITURE',
      price: second.price,
      handlers: 2,
      scheduledAt: when,
      pickup: { label: 'Ma position actuelle', ...from },
      dropoff: { name: 'Gare de Bouaké', landmark: 'Portail 3', ...to },
    });
    expect(res.body.deliveryCode).toMatch(/^\d{4}$/);
    expect(JSON.stringify(res.body)).not.toContain('commission');

    // Double appui : même commande, pas de doublon.
    const again = await order(auth, second.id).expect(201);
    expect(again.body.id).toBe(res.body.id);

    const list = await api()
      .get('/api/courses')
      .set('Authorization', auth)
      .expect(200);
    expect(list.body.courses).toHaveLength(1);
    const history = await pool.query(
      'SELECT status FROM courses.status_history WHERE course_id = $1 ORDER BY id',
      [res.body.id],
    );
    expect(history.rows.map((r) => r.status)).toEqual(['CREATED', 'SEARCHING']);
  });

  it('creates one single course when two orders arrive together', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const [a, b] = await offers(auth);
    const both = await Promise.all([order(auth, a.id), order(auth, b.id)]);
    expect(both.map((r) => r.status).sort()).toEqual([201, 409]);
    const list = await api().get('/api/courses').set('Authorization', auth);
    expect(list.body.courses).toHaveLength(1);
  });

  it('refuses another client’s offer or course, and bad input', async () => {
    const awa = `Bearer ${(await login(newPhone())).accessToken}`;
    const koffi = `Bearer ${(await login(newPhone())).accessToken}`;
    const [first] = await offers(awa);
    expect((await order(koffi, first.id).expect(404)).body.error).toBe(
      'OFFRE_INTROUVABLE',
    );

    for (const over of [
      { price: 100 },
      { vehicle: 'TRICYCLE' },
      { destination: { name: '' } },
      { pickupLabel: '<script>' },
    ]) {
      const res = await order(awa, first.id, over).expect(400);
      expect(res.body.error).toBe('REQUETE_INVALIDE');
    }

    const mine = await order(awa, first.id).expect(201);
    await api()
      .get(`/api/courses/${mine.body.id}`)
      .set('Authorization', koffi)
      .expect(404);
    await api()
      .get('/api/courses/pas-un-uuid')
      .set('Authorization', awa)
      .expect(404);
  });

  it('refuses an expired offer', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const [first] = await offers(auth);
    await pool.query(
      `UPDATE pricing.offer_requests SET expires_at = now() - interval '1 second'
        WHERE id = (SELECT request_id FROM pricing.offers WHERE id = $1)`,
      [first.id],
    );
    expect((await order(auth, first.id).expect(410)).body.error).toBe(
      'OFFRE_EXPIREE',
    );
  });

  it('cancels until loading, never after', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const cancel = (id: string) =>
      api().post(`/api/courses/${id}/annulation`).set('Authorization', auth);
    const [first] = await offers(auth);
    const course = await order(auth, first.id).expect(201);
    const cancelled = await cancel(course.body.id)
      .send({ reason: 'Plus besoin' })
      .expect(200);
    expect(cancelled.body).toMatchObject({
      status: 'CANCELLED',
      cancelReason: 'Plus besoin',
    });
    expect((await cancel(course.body.id).expect(409)).body.error).toBe(
      'ANNULATION_IMPOSSIBLE',
    );
    // L'offre d'une commande annulée ne resert pas.
    expect((await order(auth, first.id).expect(409)).body.error).toBe(
      'DEMANDE_DEJA_UTILISEE',
    );

    const [next] = await offers(auth);
    const loaded = await order(auth, next.id).expect(201);
    await pool.query(
      "UPDATE courses.courses SET status = 'LOADED' WHERE id = $1",
      [loaded.body.id],
    );
    await cancel(loaded.body.id).expect(409);
  });

  it('deletes the account: waiting orders cancelled, past ones anonymised', async () => {
    const phone = newPhone();
    const session = await login(phone);
    const auth = `Bearer ${session.accessToken}`;
    await api()
      .put('/api/moi/profil')
      .set('Authorization', auth)
      .send({ firstName: 'Awa', lastName: 'Koné', type: 'INDIVIDUAL' })
      .expect(200);
    const [first] = await offers(auth);
    const [second] = await offers(auth);
    const waiting = await order(auth, first.id).expect(201);
    const ongoing = await order(auth, second.id).expect(201);
    await pool.query(
      "UPDATE courses.courses SET status = 'EN_ROUTE' WHERE id = $1",
      [ongoing.body.id],
    );

    // Une course en route bloque la suppression.
    await api()
      .delete('/api/moi')
      .set('Authorization', auth)
      .expect(409)
      .expect((r) => expect(r.body.error).toBe('COURSE_EN_COURS'));

    await pool.query(
      "UPDATE courses.courses SET status = 'CLOSED' WHERE id = $1",
      [ongoing.body.id],
    );
    await api().delete('/api/moi').set('Authorization', auth).expect(204);

    // Session coupée, compte vidé.
    await api().get('/api/moi').set('Authorization', auth).expect(401);
    const user = await pool.query(
      'SELECT phone, email, status FROM identity.users WHERE id = $1',
      [session.user.id],
    );
    expect(user.rows[0]).toEqual({
      phone: null,
      email: null,
      status: 'deleted',
    });
    const profile = await pool.query(
      'SELECT 1 FROM identity.customer_profiles WHERE user_id = $1',
      [session.user.id],
    );
    expect(profile.rowCount).toBe(0);

    // Courses gardées pour la comptabilité, sans adresse.
    const kept = await pool.query(
      `SELECT id, status, price, pickup_label, dropoff_landmark, pickup_lat
         FROM courses.courses WHERE client_id = $1 ORDER BY created_at`,
      [session.user.id],
    );
    expect(kept.rows).toEqual([
      expect.objectContaining({
        id: waiting.body.id,
        status: 'CANCELLED',
        price: first.price,
        pickup_label: 'Adresse effacée',
        dropoff_landmark: '',
      }),
      expect.objectContaining({ id: ongoing.body.id, status: 'CLOSED' }),
    ]);
    expect(kept.rows[0].pickup_lat).toBe(7.69);

    // Le même numéro ouvre un compte neuf.
    const again = await login(phone);
    expect(again.isNewUser).toBe(true);
    expect(again.user.id).not.toBe(session.user.id);
  });

  it('attaches goods photos to the order and shows them to the client only', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const jpeg = Buffer.concat([
      Buffer.from([0xff, 0xd8, 0xff, 0xe0]),
      Buffer.alloc(2000, 7),
    ]);
    const upload = (bytes: Buffer, type: string, who = auth) =>
      api()
        .post('/api/photos')
        .set('Authorization', who)
        .set('Content-Type', type)
        .send(bytes);

    // Le type annoncé doit correspondre au contenu ; 2 Mo au plus.
    await upload(Buffer.from('pas une image'), 'image/jpeg')
      .expect(400)
      .expect((r) => expect(r.body.error).toBe('PHOTO_INVALIDE'));
    await upload(jpeg, 'image/png').expect(400);
    await upload(
      Buffer.concat([jpeg, Buffer.alloc(2 * 1024 * 1024)]),
      'image/jpeg',
    ).expect(413);

    const a = (await upload(jpeg, 'image/jpeg').expect(201)).body.id;
    const b = (await upload(jpeg, 'image/jpeg').expect(201)).body.id;

    const [first] = await offers(auth);
    const res = await order(auth, first.id, { photoIds: [a, b] }).expect(201);
    expect(res.body.photoIds).toEqual([a, b]);

    const photo = await api()
      .get(`/api/photos/${a}`)
      .set('Authorization', auth)
      .buffer(true)
      .parse((r, done) => {
        const chunks: Buffer[] = [];
        r.on('data', (c: Buffer) => chunks.push(c));
        r.on('end', () => done(null, Buffer.concat(chunks)));
      })
      .expect(200)
      .expect('Content-Type', 'image/jpeg');
    expect(Buffer.compare(photo.body as Buffer, jpeg)).toBe(0);

    // Une photo ne sert qu'une fois ; invisible pour un autre client.
    const [again] = await offers(auth);
    await order(auth, again.id, { photoIds: [a] })
      .expect(400)
      .expect((r) => expect(r.body.error).toBe('PHOTO_INTROUVABLE'));
    const other = `Bearer ${(await login(newPhone())).accessToken}`;
    await api().get(`/api/photos/${a}`).set('Authorization', other).expect(404);
  });

  it('requires a session', async () => {
    await api().get('/api/courses').expect(401);
  });
});

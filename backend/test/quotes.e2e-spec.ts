import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';
import type pg from 'pg';

// Demandes de devis (POST/GET /api/devis). Fichier séparé : application neuve,
// donc limites par adresse IP remises à zéro.
describe('Demandes de devis (e2e)', () => {
  let app: INestApplication<App>;
  let pool: pg.Pool;
  const sms: { to: string; text: string }[] = [];

  const api = () => request(app.getHttpServer());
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

  async function login(): Promise<string> {
    const phone = newPhone();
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
    return `Bearer ${res.body.accessToken}`;
  }

  const move = {
    pickup: { label: 'Zone 4, Marcory', lat: 5.2939, lng: -3.9862 },
    dropoff: { name: 'Riviera 3', area: 'Cocody', lat: 5.3698, lng: -3.9478 },
    goods: 'FURNITURE',
    trips: 2,
    handlers: 2,
    description:
      '  Déménagement 3 pièces :\r\nfrigo, armoire,   lit, 20 cartons.\n\n\n\n2e étage sans ascenseur.  ',
  };

  it('sends a quote request with photos, lists it, then withdraws it', async () => {
    const auth = await login();
    const jpeg = Buffer.concat([
      Buffer.from([0xff, 0xd8, 0xff, 0xe0]),
      Buffer.alloc(500, 3),
    ]);
    const photo = await api()
      .post('/api/photos')
      .set('Authorization', auth)
      .set('Content-Type', 'image/jpeg')
      .send(jpeg)
      .expect(201);

    const created = await api()
      .post('/api/devis')
      .set('Authorization', auth)
      .send({ ...move, photoIds: [photo.body.id] })
      .expect(201);
    expect(created.body).toMatchObject({
      status: 'OPEN',
      goods: 'FURNITURE',
      vehicle: null,
      trips: 2,
      handlers: 2,
      scheduledAt: null,
      description:
        'Déménagement 3 pièces :\nfrigo, armoire, lit, 20 cartons.\n\n2e étage sans ascenseur.',
      photoIds: [photo.body.id],
      dropoff: { name: 'Riviera 3', area: 'Cocody' },
    });

    // La photo est prise : elle ne peut plus servir à une autre demande.
    await api()
      .post('/api/devis')
      .set('Authorization', auth)
      .send({ ...move, photoIds: [photo.body.id] })
      .expect(400)
      .expect((r) => expect(r.body.error).toBe('PHOTO_INTROUVABLE'));
    // Toujours visible par son client.
    await api()
      .get(`/api/photos/${photo.body.id}`)
      .set('Authorization', auth)
      .expect(200);

    const list = await api()
      .get('/api/devis')
      .set('Authorization', auth)
      .expect(200);
    expect(list.body.quoteRequests.map((q: { id: string }) => q.id)).toEqual([
      created.body.id,
    ]);

    const other = await login();
    await api()
      .post(`/api/devis/${created.body.id}/annulation`)
      .set('Authorization', other)
      .expect(404);
    const withdrawn = await api()
      .post(`/api/devis/${created.body.id}/annulation`)
      .set('Authorization', auth)
      .expect(200);
    expect(withdrawn.body.status).toBe('CANCELLED');
    await api()
      .post(`/api/devis/${created.body.id}/annulation`)
      .set('Authorization', auth)
      .expect(409)
      .expect((r) => expect(r.body.error).toBe('DEVIS_CLOS'));
  });

  it('refuses bad requests, places abroad, past dates and too many open requests', async () => {
    const auth = await login();
    const send = (body: unknown) =>
      api()
        .post('/api/devis')
        .set('Authorization', auth)
        .send(body as object);

    await send({ ...move, description: 'court' }).expect(400);
    await send({ ...move, trips: 0 }).expect(400);
    await send({
      ...move,
      description: '<script>alert(1)</script> bonjour',
    }).expect(400);
    await send({
      ...move,
      dropoff: { ...move.dropoff, lat: 5.6037, lng: -0.187 },
    })
      .expect(400)
      .expect((r) => expect(r.body.error).toBe('HORS_ZONE'));
    await send({ ...move, scheduledAt: '2020-01-01T08:00:00Z' })
      .expect(400)
      .expect((r) => expect(r.body.error).toBe('DATE_PASSEE'));

    for (let i = 0; i < 5; i++) await send(move).expect(201);
    await send(move)
      .expect(429)
      .expect((r) => expect(r.body.error).toBe('TROP_DE_DEVIS'));

    await api().post('/api/devis').send(move).expect(401);
  });

  it('erases quote requests with the account', async () => {
    const auth = await login();
    const created = await api()
      .post('/api/devis')
      .set('Authorization', auth)
      .send(move)
      .expect(201);
    await api().delete('/api/moi').set('Authorization', auth).expect(204);
    const { rowCount } = await pool.query(
      'SELECT 1 FROM courses.quote_requests WHERE id = $1',
      [created.body.id],
    );
    expect(rowCount).toBe(0);
  });
});

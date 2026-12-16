import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';
import type pg from 'pg';

// Adresses enregistrées (/api/adresses). Fichier séparé : application neuve,
// donc limites par adresse IP remises à zéro.
describe('Adresses enregistrées (e2e)', () => {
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

  const home = {
    label: '  Maison ',
    name: 'Riviera 3',
    area: 'Cocody, Abidjan',
    lat: 5.3698,
    lng: -3.9478,
  };

  it('saves, lists, renames and deletes addresses, for their owner only', async () => {
    const auth = await login();
    const added = await api()
      .post('/api/adresses')
      .set('Authorization', auth)
      .send(home)
      .expect(201);
    expect(added.body).toMatchObject({ label: 'Maison', name: 'Riviera 3' });
    await api()
      .post('/api/adresses')
      .set('Authorization', auth)
      .send({ ...home, label: 'Bureau', name: 'Plateau' })
      .expect(201);

    const list = await api()
      .get('/api/adresses')
      .set('Authorization', auth)
      .expect(200);
    expect(list.body.places.map((p: { label: string }) => p.label)).toEqual([
      'Maison',
      'Bureau',
    ]);

    const other = await login();
    await api()
      .get('/api/adresses')
      .set('Authorization', other)
      .expect(200)
      .expect((r) => expect(r.body.places).toEqual([]));
    await api()
      .patch(`/api/adresses/${added.body.id}`)
      .set('Authorization', other)
      .send({ label: 'Volée' })
      .expect(404);
    await api()
      .delete(`/api/adresses/${added.body.id}`)
      .set('Authorization', other)
      .expect(404);

    const renamed = await api()
      .patch(`/api/adresses/${added.body.id}`)
      .set('Authorization', auth)
      .send({ label: 'Chez moi' })
      .expect(200);
    expect(renamed.body.label).toBe('Chez moi');
    await api()
      .delete(`/api/adresses/${added.body.id}`)
      .set('Authorization', auth)
      .expect(204);
    await api()
      .delete(`/api/adresses/${added.body.id}`)
      .set('Authorization', auth)
      .expect(404);
    const after = await api()
      .get('/api/adresses')
      .set('Authorization', auth)
      .expect(200);
    expect(after.body.places).toHaveLength(1);
  });

  it('refuses empty names, places abroad and more than 20 addresses', async () => {
    const auth = await login();
    const add = (body: object) =>
      api().post('/api/adresses').set('Authorization', auth).send(body);
    await add({ ...home, label: '   ' }).expect(400);
    await add({ ...home, label: 'x'.repeat(41) }).expect(400);
    await add({ ...home, lat: 5.6037, lng: -0.187 })
      .expect(400)
      .expect((r) => expect(r.body.error).toBe('HORS_ZONE'));
    for (let i = 0; i < 20; i++)
      await add({ ...home, label: `Lieu ${i}` }).expect(201);
    await add(home)
      .expect(429)
      .expect((r) => expect(r.body.error).toBe('TROP_D_ADRESSES'));
    await api().get('/api/adresses').expect(401);
  });

  it('erases saved addresses with the account', async () => {
    const auth = await login();
    const added = await api()
      .post('/api/adresses')
      .set('Authorization', auth)
      .send(home)
      .expect(201);
    await api().delete('/api/moi').set('Authorization', auth).expect(204);
    const { rowCount } = await pool.query(
      'SELECT 1 FROM pricing.saved_places WHERE id = $1',
      [added.body.id],
    );
    expect(rowCount).toBe(0);
  });
});

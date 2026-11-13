import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import pg from 'pg';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';

// Profil client contre la vraie base (docker compose up db). Fichier séparé :
// application neuve, donc limites par adresse IP remises à zéro.
describe('Profil client (e2e)', () => {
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

  it('is absent at first, then saved, cleaned and reported by /moi', async () => {
    const session = await login(newPhone());
    const auth = `Bearer ${session.accessToken}`;
    expect(session.user).toMatchObject({ profileComplete: false });

    await api()
      .get('/api/moi/profil')
      .set('Authorization', auth)
      .expect(404)
      .expect((r) => expect(r.body.error).toBe('PROFIL_ABSENT'));

    const saved = await api()
      .put('/api/moi/profil')
      .set('Authorization', auth)
      .send({ firstName: '  Awa ', lastName: 'Koné', type: 'INDIVIDUAL' })
      .expect(200);
    expect(saved.body).toMatchObject({
      firstName: 'Awa',
      lastName: 'Koné',
      type: 'INDIVIDUAL',
      companyName: null,
    });

    // Modification : passe en compte entreprise.
    await api()
      .put('/api/moi/profil')
      .set('Authorization', auth)
      .send({
        firstName: 'Awa',
        lastName: "N'Guessan-Koné",
        type: 'BUSINESS',
        companyName: 'Ets Koné  & Fils',
      })
      .expect(200);
    const read = await api()
      .get('/api/moi/profil')
      .set('Authorization', auth)
      .expect(200);
    expect(read.body).toMatchObject({
      lastName: "N'Guessan-Koné",
      type: 'BUSINESS',
      companyName: 'Ets Koné & Fils',
    });

    const me = await api().get('/api/moi').set('Authorization', auth);
    expect(me.body.profileComplete).toBe(true);
  });

  it('validates strictly', async () => {
    const auth = `Bearer ${(await login(newPhone())).accessToken}`;
    const put = (body: object) =>
      api().put('/api/moi/profil').set('Authorization', auth).send(body);

    for (const body of [
      { firstName: '', lastName: 'Koné', type: 'INDIVIDUAL' },
      { firstName: '<script>', lastName: 'Koné', type: 'INDIVIDUAL' },
      { firstName: 'Awa', lastName: 'Koné', type: 'BUSINESS' },
      {
        firstName: 'Awa',
        lastName: 'Koné',
        type: 'INDIVIDUAL',
        companyName: 'Ets',
      },
      { firstName: 'Awa', lastName: 'Koné', type: 'AUTRE' },
      {
        firstName: 'Awa',
        lastName: 'Koné',
        type: 'INDIVIDUAL',
        role: 'admin',
      },
      { firstName: 'A'.repeat(51), lastName: 'Koné', type: 'INDIVIDUAL' },
    ]) {
      const res = await put(body).expect(400);
      expect(res.body.error).toBe('REQUETE_INVALIDE');
    }
  });

  it('requires a session and a client account', async () => {
    await api()
      .put('/api/moi/profil')
      .send({ firstName: 'Awa', lastName: 'Koné', type: 'INDIVIDUAL' })
      .expect(401);

    const session = await login(newPhone());
    await pool.query(
      "UPDATE identity.users SET role = 'carrier' WHERE id = $1",
      [session.user.id],
    );
    // Le rôle est dans le jeton : il faut le renouveler pour qu'il change.
    const fresh = await api()
      .post('/api/auth/renouveler')
      .send({ refreshToken: session.refreshToken })
      .expect(200);
    await api()
      .get('/api/moi/profil')
      .set('Authorization', `Bearer ${fresh.body.accessToken}`)
      .expect(403);
  });
});

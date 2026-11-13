import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import pg from 'pg';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';

// « J'ai déjà un compte » (purpose = login) contre la vraie base. Fichier séparé :
// application neuve, donc limites par adresse IP remises à zéro.
describe('Connexion à un compte existant (e2e)', () => {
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

  it('login: unknown number is refused without sending anything', async () => {
    const phone = newPhone();
    const before = sms.length;
    const res = await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: phone, purpose: 'login' })
      .expect(404);
    expect(res.body.error).toBe('COMPTE_INTROUVABLE');
    expect(sms.length).toBe(before);
    const { rowCount } = await pool.query(
      'SELECT 1 FROM identity.otp_challenges WHERE destination = $1',
      [`+225${phone}`],
    );
    expect(rowCount).toBe(0);
  });

  it('login: existing number receives a code and logs in', async () => {
    const phone = newPhone();
    await login(phone); // inscription
    await pool.query(
      `UPDATE identity.otp_challenges SET created_at = now() - interval '1 minute'
        WHERE destination = $1`,
      [`+225${phone}`],
    );
    await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: phone, purpose: 'login' })
      .expect(202);
    const res = await api()
      .post('/api/auth/otp/verification')
      .send({ channel: 'sms', destination: phone, code: lastCode() })
      .expect(200);
    expect(res.body.isNewUser).toBe(false);
  });

  it('rejects an unknown purpose', async () => {
    await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: newPhone(), purpose: 'admin' })
      .expect(400);
  });
});

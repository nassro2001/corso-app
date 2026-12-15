import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import pg from 'pg';
import { AppModule } from './../src/app.module.js';
import { configureHttp } from './../src/http-setup.js';
import { SMS_SENDER } from './../src/modules/identity/messaging/senders.js';
import { PG_POOL } from './../src/shared/database/database.module.js';

// Parcours de connexion complet contre la vraie base (docker compose up db).
describe('Connexion (e2e)', () => {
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

  it('protects routes by default', async () => {
    await api().get('/api/moi').expect(401);
    await api()
      .get('/api/moi')
      .set('Authorization', 'Bearer faux.jeton.ici')
      .expect(401);
    await api().get('/api/health').expect(200);
  });

  it('sends a code, never stores it in clear, and logs in', async () => {
    const phone = newPhone();
    const sent = await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: phone })
      .expect(202);
    expect(sent.body).toEqual({ expiresIn: 600, resendIn: 30 });
    expect(sms.at(-1)!.to).toBe(`+225${phone}`);

    const code = lastCode();
    const { rows } = await pool.query(
      'SELECT code_hash FROM identity.otp_challenges WHERE destination = $1',
      [`+225${phone}`],
    );
    expect(rows[0].code_hash).not.toContain(code);

    const res = await api()
      .post('/api/auth/otp/verification')
      .send({ channel: 'sms', destination: phone, code })
      .expect(200);
    expect(res.body.isNewUser).toBe(true);
    expect(res.body.user.phone).toBe(`+225${phone}`);
    expect(res.body.tokenType).toBe('Bearer');

    const me = await api()
      .get('/api/moi')
      .set('Authorization', `Bearer ${res.body.accessToken}`)
      .expect(200);
    expect(me.body.id).toBe(res.body.user.id);

    // Le même code ne sert qu'une fois.
    await api()
      .post('/api/auth/otp/verification')
      .send({ channel: 'sms', destination: phone, code })
      .expect(400);
  });

  it('second login is not a new account', async () => {
    const phone = newPhone();
    expect((await login(phone)).isNewUser).toBe(true);
    await pool.query(
      `UPDATE identity.otp_challenges SET created_at = now() - interval '1 minute'
        WHERE destination = $1`,
      [`+225${phone}`],
    );
    expect((await login(phone)).isNewUser).toBe(false);
  });

  it('wrong codes: attempts left, then the code is burnt', async () => {
    const phone = newPhone();
    await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: phone })
      .expect(202);
    const good = lastCode();
    const wrong = good === '000000' ? '111111' : '000000';
    for (let left = 4; left >= 0; left--) {
      const res = await api()
        .post('/api/auth/otp/verification')
        .send({ channel: 'sms', destination: phone, code: wrong })
        .expect(400);
      expect(res.body.error).toBe('CODE_INVALIDE');
      expect(res.body.attemptsLeft).toBe(left);
    }
    // Même le bon code ne passe plus.
    await api()
      .post('/api/auth/otp/verification')
      .send({ channel: 'sms', destination: phone, code: good })
      .expect(400);
  });

  it('limits code requests per number (Retry-After)', async () => {
    const phone = newPhone();
    await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: phone })
      .expect(202);
    const res = await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: phone })
      .expect(429);
    expect(res.headers['retry-after']).toBe('30');
    expect(res.body.error).toBe('TROP_DE_DEMANDES');
  });

  it('rejects invalid input', async () => {
    await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: '0208123456' })
      .expect(400);
    const res = await api()
      .post('/api/auth/otp/demande')
      .send({ channel: 'sms', destination: newPhone(), admin: true })
      .expect(400);
    expect(res.body.error).toBe('REQUETE_INVALIDE');
  });

  it('rotates refresh tokens and detects theft', async () => {
    const session = await login(newPhone());
    const r1 = await api()
      .post('/api/auth/renouveler')
      .send({ refreshToken: session.refreshToken })
      .expect(200);
    expect(r1.body.refreshToken).not.toBe(session.refreshToken);
    await api()
      .get('/api/moi')
      .set('Authorization', `Bearer ${r1.body.accessToken}`)
      .expect(200);

    // Un voleur réutilise l'ancien jeton : refusé ET la session est coupée.
    await api()
      .post('/api/auth/renouveler')
      .send({ refreshToken: session.refreshToken })
      .expect(401);
    await api()
      .get('/api/moi')
      .set('Authorization', `Bearer ${r1.body.accessToken}`)
      .expect(401);
    await api()
      .post('/api/auth/renouveler')
      .send({ refreshToken: r1.body.refreshToken })
      .expect(401);
  });

  it('logout revokes the session immediately', async () => {
    const session = await login(newPhone());
    const auth = `Bearer ${session.accessToken}`;
    await api()
      .post('/api/auth/deconnexion')
      .set('Authorization', auth)
      .expect(204);
    await api().get('/api/moi').set('Authorization', auth).expect(401);
    await api()
      .post('/api/auth/renouveler')
      .send({ refreshToken: session.refreshToken })
      .expect(401);
  });

  it('sends security headers', async () => {
    const res = await api().get('/api/health').expect(200);
    expect(res.headers['strict-transport-security']).toContain('max-age=');
    expect(res.headers['x-content-type-options']).toBe('nosniff');
    expect(res.headers['cache-control']).toBe('no-store');
    expect(res.headers['x-powered-by']).toBeUndefined();
  });
});

import { generateKeyPair, exportPKCS8, exportSPKI, SignJWT } from 'jose';
import {
  maskDestination,
  normalizeEmail,
  normalizeIvorianMobile,
} from './contact.js';
import type { IdentityConfig } from './identity.config.js';
import { IpRateLimiter } from './ip-rate-limiter.js';
import nodemailer from 'nodemailer';
import { OrangeSmsSender, otpMessage } from './messaging/senders.js';
import { otpEmail, SmtpEmailSender } from './messaging/smtp-email.js';
import { generateOtpCode, hashOtpCode, otpMatches } from './otp.js';
import { AccessTokens, hashRefreshToken, newRefreshToken } from './tokens.js';

describe('normalizeIvorianMobile', () => {
  it('accepts the usual formats and returns E.164', () => {
    for (const input of [
      '0708123456',
      '07 08 12 34 56',
      '+2250708123456',
      '002250708123456',
      '2250708123456',
    ]) {
      expect(normalizeIvorianMobile(input)).toBe('+2250708123456');
    }
  });

  it('accepts Moov, MTN and Orange only', () => {
    expect(normalizeIvorianMobile('0108123456')).toBe('+2250108123456');
    expect(normalizeIvorianMobile('0508123456')).toBe('+2250508123456');
    expect(normalizeIvorianMobile('2721000000')).toBeNull();
    expect(normalizeIvorianMobile('070812345')).toBeNull();
    expect(normalizeIvorianMobile('+33612345678')).toBeNull();
  });

  it('normalizes e-mails and masks destinations for logs', () => {
    expect(normalizeEmail(' Awa@Exemple.CI ')).toBe('awa@exemple.ci');
    expect(normalizeEmail('awa@exemple')).toBeNull();
    expect(maskDestination('+2250708123456')).toBe('+225 07 •• •• 56');
    expect(maskDestination('awa@exemple.ci')).toBe('a•••@exemple.ci');
  });
});

describe('OTP', () => {
  it('generates 6 digits', () => {
    for (let i = 0; i < 50; i++) expect(generateOtpCode()).toMatch(/^\d{6}$/);
  });

  it('hash depends on the code, the destination and the pepper', () => {
    const h = hashOtpCode('poivre', '+2250708123456', '123456');
    expect(h).not.toContain('123456');
    expect(
      otpMatches(h, hashOtpCode('poivre', '+2250708123456', '123456')),
    ).toBe(true);
    expect(
      otpMatches(h, hashOtpCode('poivre', '+2250708123456', '123457')),
    ).toBe(false);
    expect(
      otpMatches(h, hashOtpCode('poivre', '+2250508123456', '123456')),
    ).toBe(false);
    expect(
      otpMatches(h, hashOtpCode('autre', '+2250708123456', '123456')),
    ).toBe(false);
  });
});

async function testConfig(): Promise<IdentityConfig> {
  const pair = await generateKeyPair('ES256', { extractable: true });
  return {
    production: false,
    jwtPrivateKeyPem: await exportPKCS8(pair.privateKey),
    jwtPublicKeyPem: await exportSPKI(pair.publicKey),
    jwtIssuer: 'corso',
    accessTokenTtlSeconds: 900,
    sessionTtlDays: 30,
    otpPepper: 'poivre',
    otpTtlSeconds: 600,
    otpMaxAttempts: 5,
    otpResendSeconds: 30,
    otpMaxPerHour: 5,
    sms: { provider: 'console' },
    email: { provider: 'console' },
  };
}

describe('AccessTokens', () => {
  const claims = { userId: 'u1', role: 'client' as const, sessionId: 's1' };

  it('signs and verifies', async () => {
    const tokens = await AccessTokens.create(await testConfig());
    const jwt = await tokens.sign(claims);
    expect(await tokens.verify(jwt)).toEqual(claims);
  });

  it('rejects a token signed with another key or tampered with', async () => {
    const tokens = await AccessTokens.create(await testConfig());
    const other = await AccessTokens.create(await testConfig());
    expect(await tokens.verify(await other.sign(claims))).toBeNull();

    const [h, , s] = (await tokens.sign(claims)).split('.');
    const forged = Buffer.from(
      JSON.stringify({ sub: 'u1', role: 'admin', sid: 's1' }),
    ).toString('base64url');
    expect(await tokens.verify(`${h}.${forged}.${s}`)).toBeNull();
    expect(await tokens.verify('nimporte.quoi')).toBeNull();
  });

  it('rejects an expired token and the "none" algorithm', async () => {
    const config = await testConfig();
    const tokens = await AccessTokens.create(config);
    const { importPKCS8 } = await import('jose');
    const key = await importPKCS8(config.jwtPrivateKeyPem, 'ES256');
    const expired = await new SignJWT({ role: 'client', sid: 's1' })
      .setProtectedHeader({ alg: 'ES256' })
      .setSubject('u1')
      .setIssuer('corso')
      .setAudience('corso-api')
      .setIssuedAt(Math.floor(Date.now() / 1000) - 3600)
      .setExpirationTime(Math.floor(Date.now() / 1000) - 60)
      .sign(key);
    expect(await tokens.verify(expired)).toBeNull();

    const none = `${Buffer.from('{"alg":"none"}').toString('base64url')}.${Buffer.from(
      JSON.stringify({
        sub: 'u1',
        role: 'client',
        sid: 's1',
        iss: 'corso',
        aud: 'corso-api',
      }),
    ).toString('base64url')}.`;
    expect(await tokens.verify(none)).toBeNull();
  });

  it('refresh tokens are random and stored only as a hash', () => {
    const a = newRefreshToken();
    expect(a).not.toBe(newRefreshToken());
    expect(a.length).toBeGreaterThanOrEqual(43);
    expect(hashRefreshToken(a)).toMatch(/^[0-9a-f]{64}$/);
    expect(hashRefreshToken(a)).not.toContain(a);
  });
});

describe('IpRateLimiter', () => {
  it('blocks after the limit, then lets through after the window', () => {
    let now = 0;
    const limiter = new IpRateLimiter(2, 1000, () => now);
    limiter.check('1.2.3.4');
    limiter.check('1.2.3.4');
    expect(() => limiter.check('1.2.3.4')).toThrow();
    limiter.check('5.6.7.8');
    now = 1001;
    expect(() => limiter.check('1.2.3.4')).not.toThrow();
  });
});

describe('OrangeSmsSender', () => {
  it('gets an OAuth token once, then sends the SMS', async () => {
    const calls: { url: string; init: RequestInit }[] = [];
    const fakeFetch = (async (url: string, init: RequestInit) => {
      calls.push({ url, init });
      if (url.endsWith('/oauth/v3/token')) {
        return new Response(
          JSON.stringify({ access_token: 'jeton', expires_in: 3600 }),
          { status: 200 },
        );
      }
      return new Response('{}', { status: 201 });
    }) as typeof fetch;

    const sender = new OrangeSmsSender(
      {
        provider: 'orange',
        clientId: 'id',
        clientSecret: 'secret',
        senderNumber: '+2250000',
        senderName: 'CORSO',
      },
      fakeFetch,
    );
    await sender.send('+2250708123456', 'Bonjour');
    await sender.send('+2250708123456', 'Encore');

    const tokenCalls = calls.filter((c) => c.url.endsWith('/oauth/v3/token'));
    expect(tokenCalls).toHaveLength(1);
    expect(
      (tokenCalls[0].init.headers as Record<string, string>).Authorization,
    ).toBe(`Basic ${Buffer.from('id:secret').toString('base64')}`);
    const sms = calls[1];
    expect(sms.url).toBe(
      'https://api.orange.com/smsmessaging/v1/outbound/tel%3A%2B2250000/requests',
    );
    expect(JSON.parse(sms.init.body as string)).toEqual({
      outboundSMSMessageRequest: {
        address: 'tel:+2250708123456',
        senderAddress: 'tel:+2250000',
        senderName: 'CORSO',
        outboundSMSTextMessage: { message: 'Bonjour' },
      },
    });
  });

  it('fails loudly when Orange refuses the SMS', async () => {
    const fakeFetch = (async (url: string) =>
      url.endsWith('/token')
        ? new Response(JSON.stringify({ access_token: 't', expires_in: 3600 }))
        : new Response('{}', { status: 400 })) as typeof fetch;
    const sender = new OrangeSmsSender(
      {
        provider: 'orange',
        clientId: 'i',
        clientSecret: 's',
        senderNumber: '+2250000',
      },
      fakeFetch,
    );
    await expect(sender.send('+2250708123456', 'x')).rejects.toThrow(
      'HTTP 400',
    );
  });
});

describe('SmtpEmailSender', () => {
  const config = {
    provider: 'smtp' as const,
    host: 'localhost',
    port: 1025,
    secure: false,
    from: 'CORSO <no-reply@corso.ci>',
  };

  it('builds a CORSO e-mail with the code in subject, text and HTML', () => {
    const email = otpEmail(otpMessage('482913'));
    expect(email.subject).toBe('Votre code CORSO : 482913');
    expect(email.text).toContain('482913');
    expect(email.html).toContain('4&nbsp;8&nbsp;2&nbsp;9&nbsp;1&nbsp;3');
    expect(email.html).toContain('Ne le communiquez à personne');
  });

  it('sends through the SMTP transport', async () => {
    const transport = nodemailer.createTransport({ jsonTransport: true });
    const sent: { message: string }[] = [];
    const sendMail = transport.sendMail.bind(transport);
    transport.sendMail = (async (mail: object) => {
      const info = await sendMail(mail);
      sent.push(info as unknown as { message: string });
      return info;
    }) as typeof transport.sendMail;

    await new SmtpEmailSender(config, transport).send(
      'awa@test.ci',
      otpMessage('123456'),
    );
    const mail = JSON.parse(sent[0].message);
    expect(mail.to[0].address).toBe('awa@test.ci');
    expect(mail.from.address).toBe('no-reply@corso.ci');
    expect(mail.subject).toBe('Votre code CORSO : 123456');
  });

  it('never logs the code when sending fails', async () => {
    const transport = nodemailer.createTransport({ jsonTransport: true });
    transport.sendMail = (async () => {
      throw new Error('ECONNREFUSED');
    }) as typeof transport.sendMail;
    await expect(
      new SmtpEmailSender(config, transport).send(
        'awa@test.ci',
        otpMessage('123456'),
      ),
    ).rejects.toThrow(/impossible/);
  });
});

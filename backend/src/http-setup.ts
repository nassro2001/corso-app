import type { INestApplication } from '@nestjs/common';
import type { NestExpressApplication } from '@nestjs/platform-express';
import {
  DocumentBuilder,
  SwaggerModule,
  type OpenAPIObject,
} from '@nestjs/swagger';
import helmet from 'helmet';
import type { NextFunction, Request, Response } from 'express';

/**
 * Réglages HTTP communs au serveur et aux tests : préfixe /api, en-têtes de
 * sécurité, taille de requête limitée, HTTPS obligatoire en production.
 */
export function configureHttp(app: INestApplication): void {
  const express = app as NestExpressApplication;
  const production = process.env.NODE_ENV === 'production';

  app.setGlobalPrefix('api');
  express.disable('x-powered-by');
  // Derrière le répartiteur de charge AWS : l'IP réelle vient de X-Forwarded-For.
  if (production) express.set('trust proxy', 1);
  express.useBodyParser('json', { limit: '20kb' });
  // Photos de la marchandise (POST /api/photos) : l'image brute, 2 Mo au plus.
  express.useBodyParser('raw', {
    type: ['image/jpeg', 'image/png', 'image/webp'],
    limit: '2mb',
  });

  app.use(
    helmet({
      // HSTS : le navigateur / l'appli refuse ensuite toute connexion non chiffrée.
      strictTransportSecurity: { maxAge: 63_072_000, includeSubDomains: true },
      // La page de documentation /api/docs (hors production) a besoin de scripts.
      contentSecurityPolicy: production ? undefined : false,
    }),
  );
  // Aucune réponse de l'API ne doit rester dans un cache intermédiaire.
  app.use((_req: Request, res: Response, next: NextFunction) => {
    res.setHeader('Cache-Control', 'no-store');
    next();
  });

  if (production) {
    // Refuse tout appel arrivé en HTTP clair (le TLS s'arrête au répartiteur).
    app.use((req: Request, res: Response, next: NextFunction) => {
      if (req.secure) return next();
      res.status(403).json({
        statusCode: 403,
        error: 'HTTPS_OBLIGATOIRE',
        message: 'Utilisez HTTPS.',
      });
    });
  }
}

export function openApiDocument(app: INestApplication): OpenAPIObject {
  const config = new DocumentBuilder()
    .setTitle('API CORSO')
    .setDescription(
      "API de l'application CORSO (transport de marchandises, Côte d'Ivoire).\n\n" +
        'Authentification : `Authorization: Bearer <accessToken>` (jeton de 15 min), ' +
        'renouvelé avec `POST /api/auth/renouveler`. En production : HTTPS uniquement.',
    )
    .setVersion('0.1.0')
    .addServer('http://localhost:3001', 'Développement (ordinateur)')
    .addServer('http://10.0.2.2:3001', 'Développement (émulateur Android)')
    .addBearerAuth({ type: 'http', scheme: 'bearer', bearerFormat: 'JWT' })
    .build();
  return SwaggerModule.createDocument(app, config);
}

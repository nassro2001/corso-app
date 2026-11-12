import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { SwaggerModule } from '@nestjs/swagger';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { AppModule } from './app.module.js';
import { configureHttp, openApiDocument } from './http-setup.js';

// En local, charge backend/.env s'il existe (en CI/Docker, les variables viennent de l'environnement).
if (existsSync('.env')) process.loadEnvFile('.env');

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule);
  configureHttp(app);
  app.enableShutdownHooks();

  const document = openApiDocument(app);

  // `node dist/main.js --openapi chemin.json` : écrit la doc et s'arrête.
  const out = process.argv.indexOf('--openapi');
  if (out !== -1) {
    const path = process.argv[out + 1];
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, `${JSON.stringify(document, null, 2)}\n`);
    await app.close();
    return;
  }

  // Documentation interactive : jamais exposée en production.
  if (process.env.NODE_ENV !== 'production') {
    SwaggerModule.setup('api/docs', app, document, {
      jsonDocumentUrl: 'api/docs/openapi.json',
    });
  }
  await app.listen(process.env.PORT ?? 3000);
}
await bootstrap();

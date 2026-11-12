import { existsSync } from 'node:fs';
import { defineConfig } from 'vitest/config';

// En local, lit backend/.env (adresse de la base) ; en CI, l'environnement suffit.
if (existsSync('.env')) process.loadEnvFile('.env');

export default defineConfig({
  resolve: { tsconfigPaths: true },
  test: {
    globals: true,
    root: './',
    include: ['**/*.e2e-spec.ts'],
    // Les fichiers e2e partagent la base : un fichier à la fois.
    fileParallelism: false,
  },
});

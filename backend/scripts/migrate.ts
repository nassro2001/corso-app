import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import pg from 'pg';

// Applique dans l'ordre les fichiers migrations/*.sql pas encore appliqués.
const dir = join(import.meta.dirname, '..', 'migrations');
const client = new pg.Client({ connectionString: process.env.DATABASE_URL });

await client.connect();
try {
  await client.query(
    'CREATE TABLE IF NOT EXISTS public.schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())',
  );
  const { rows } = await client.query<{ name: string }>(
    'SELECT name FROM public.schema_migrations',
  );
  const applied = new Set(rows.map((row) => row.name));
  for (const name of readdirSync(dir)
    .filter((f) => f.endsWith('.sql'))
    .sort()) {
    if (applied.has(name)) continue;
    await client.query('BEGIN');
    try {
      await client.query(readFileSync(join(dir, name), 'utf8'));
      await client.query(
        'INSERT INTO public.schema_migrations (name) VALUES ($1)',
        [name],
      );
      await client.query('COMMIT');
      console.log(`Migration appliquée : ${name}`);
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    }
  }
} finally {
  await client.end();
}

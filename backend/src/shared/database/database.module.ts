import { Global, Module, OnApplicationShutdown, Inject } from '@nestjs/common';
import pg from 'pg';

export const PG_POOL = Symbol('PG_POOL');

// Une seule base PostgreSQL ; chaque module a son propre schéma
// (voir migrations/) et ne lit jamais les tables d'un autre module.
@Global()
@Module({
  providers: [
    {
      provide: PG_POOL,
      useFactory: () =>
        new pg.Pool({ connectionString: process.env.DATABASE_URL }),
    },
  ],
  exports: [PG_POOL],
})
export class DatabaseModule implements OnApplicationShutdown {
  constructor(@Inject(PG_POOL) private readonly pool: pg.Pool) {}

  async onApplicationShutdown(): Promise<void> {
    await this.pool.end();
  }
}

import { Global, Module } from '@nestjs/common';
import { DOMAIN_EVENT_BUS } from './events/domain-event.js';
import { InMemoryDomainEventBus } from './events/in-memory-domain-event-bus.js';
import { DatabaseModule } from './database/database.module.js';
import { HealthController } from './health/health.controller.js';

@Global()
@Module({
  imports: [DatabaseModule],
  controllers: [HealthController],
  providers: [{ provide: DOMAIN_EVENT_BUS, useClass: InMemoryDomainEventBus }],
  exports: [DOMAIN_EVENT_BUS],
})
export class SharedModule {}

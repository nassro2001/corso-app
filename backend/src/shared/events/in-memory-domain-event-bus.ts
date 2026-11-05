import { Injectable, Logger } from '@nestjs/common';
import type {
  DomainEvent,
  DomainEventBus,
  DomainEventHandler,
} from './domain-event.js';

// Implémentation en mémoire, suffisante tant que tout tourne dans un seul
// processus. Pour passer aux microservices, on la remplace par une
// implémentation Amazon SQS/SNS sans toucher aux modules.
@Injectable()
export class InMemoryDomainEventBus implements DomainEventBus {
  private readonly logger = new Logger(InMemoryDomainEventBus.name);
  private readonly handlers = new Map<string, DomainEventHandler[]>();

  subscribe<E extends DomainEvent>(
    type: E['type'],
    handler: DomainEventHandler<E>,
  ): void {
    const list = this.handlers.get(type) ?? [];
    list.push(handler as DomainEventHandler);
    this.handlers.set(type, list);
  }

  async publish(event: DomainEvent): Promise<void> {
    const list = this.handlers.get(event.type) ?? [];
    const results = await Promise.allSettled(
      list.map(async (handler) => handler(event)),
    );
    for (const result of results) {
      if (result.status === 'rejected') {
        this.logger.error(`Échec d'un abonné à ${event.type}`, result.reason);
      }
    }
  }
}

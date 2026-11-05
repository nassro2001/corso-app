import { Inject, Injectable, Logger, OnModuleInit } from '@nestjs/common';
import {
  DOMAIN_EVENT_BUS,
  type DomainEventBus,
} from '../../shared/events/domain-event.js';
import type { CourseDeliveredEvent } from '../courses/index.js';

// Exemple de communication entre modules : Notifications écoute la livraison
// publiée par Courses, sans appeler son code.
@Injectable()
export class CourseDeliveredListener implements OnModuleInit {
  private readonly logger = new Logger(CourseDeliveredListener.name);

  constructor(@Inject(DOMAIN_EVENT_BUS) private readonly bus: DomainEventBus) {}

  onModuleInit(): void {
    this.bus.subscribe<CourseDeliveredEvent>('course.delivered', (event) =>
      this.handle(event),
    );
  }

  handle(event: CourseDeliveredEvent): void {
    // À brancher : notification push au client avec la preuve et le reçu.
    this.logger.log(
      `Course ${event.payload.courseId} livrée, client ${event.payload.clientId} à prévenir`,
    );
  }
}

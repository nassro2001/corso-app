import type { DomainEvent } from '../../shared/events/domain-event.js';

// Événements publiés par le module Courses et écoutés par les autres modules
// (Paiements pour le versement, Notifications pour prévenir le client).
export type CourseDeliveredEvent = DomainEvent<
  'course.delivered',
  { courseId: string; carrierId: string; clientId: string }
>;

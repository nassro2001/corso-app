// API publique du module Courses : les autres modules n'importent que ce fichier.
export { CoursesModule } from './courses.module.js';
export { CourseStatus, canTransition } from './course-status.js';
export type { CourseDeliveredEvent } from './course-events.js';

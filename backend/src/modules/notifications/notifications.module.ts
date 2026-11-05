import { Module } from '@nestjs/common';
import { CourseDeliveredListener } from './course-delivered.listener.js';

// Notifications : push (Firebase), SMS et e-mails.
@Module({
  providers: [CourseDeliveredListener],
})
export class NotificationsModule {}

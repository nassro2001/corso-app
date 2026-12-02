import { Module } from '@nestjs/common';
import { PricingModule } from '../pricing/index.js';
import { CoursesController } from './courses.controller.js';
import { CoursesRepository } from './courses.repository.js';

// Courses : commandes (créées à partir d'une offre choisie), statuts, annulation ;
// puis preuves de prise en charge et de livraison.
@Module({
  imports: [PricingModule],
  controllers: [CoursesController],
  providers: [CoursesRepository],
})
export class CoursesModule {}

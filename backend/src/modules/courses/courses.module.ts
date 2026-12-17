import { Module } from '@nestjs/common';
import { IdentityModule } from '../identity/index.js';
import { PricingModule } from '../pricing/index.js';
import { CoursesAccountDeletion } from './courses-account-deletion.js';
import { CoursesController } from './courses.controller.js';
import { CoursesRepository } from './courses.repository.js';
import { PhotosController } from './photos.controller.js';
import { PhotosRepository } from './photos.repository.js';
import { QuotesController } from './quotes.controller.js';
import { QuotesRepository } from './quotes.repository.js';

// Courses : commandes (créées à partir d'une offre choisie), statuts, annulation ;
// puis preuves de prise en charge et de livraison.
@Module({
  imports: [IdentityModule, PricingModule],
  controllers: [CoursesController, PhotosController, QuotesController],
  providers: [
    CoursesRepository,
    PhotosRepository,
    QuotesRepository,
    CoursesAccountDeletion,
  ],
})
export class CoursesModule {}

import { Module } from '@nestjs/common';
import { CarrierDirectory } from './carrier-directory.js';

// Transporteurs : profils, véhicules et tarifs de chacun ; puis documents et
// validation (appli transporteur et back-office).
@Module({ providers: [CarrierDirectory], exports: [CarrierDirectory] })
export class CarriersModule {}

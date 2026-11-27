import { Module } from '@nestjs/common';
import { PlacesModule } from '../places/places.module.js';
import { ReviewsController } from './reviews.controller.js';
import { ReviewsService } from './reviews.service.js';

@Module({ imports: [PlacesModule], controllers: [ReviewsController], providers: [ReviewsService] })
export class ReviewsModule {}

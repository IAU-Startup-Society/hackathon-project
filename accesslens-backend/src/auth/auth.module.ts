import { Module } from '@nestjs/common';
import { AuthController } from './auth.controller.js';
import { BearerAuthGuard } from './auth.guard.js';
import { AuthService } from './auth.service.js';
import { TokenService } from './tokens.js';

@Module({
  controllers: [AuthController],
  providers: [AuthService, TokenService, BearerAuthGuard],
  exports: [AuthService, TokenService, BearerAuthGuard],
})
export class AuthModule {}

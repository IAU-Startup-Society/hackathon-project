import { Global, Module } from '@nestjs/common';
import { APP_CONFIG, AppConfig } from '../config/config.js';
import { LocalStorageAdapter } from './local-storage.adapter.js';
import { STORAGE_SERVICE } from './storage.service.js';

@Global()
@Module({
  providers: [
    {
      provide: STORAGE_SERVICE,
      inject: [APP_CONFIG],
      useFactory: (config: AppConfig) => new LocalStorageAdapter(config.STORAGE_LOCAL_DIR),
    },
  ],
  exports: [STORAGE_SERVICE],
})
export class StorageModule {}

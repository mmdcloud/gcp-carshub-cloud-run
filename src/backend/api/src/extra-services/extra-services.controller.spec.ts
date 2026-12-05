import { Test, TestingModule } from '@nestjs/testing';
import { JwtService } from '@nestjs/jwt';
import { ExtraServicesController } from './extra-services.controller';
import { ExtraServicesService } from './extra-services.service';

describe('ExtraServicesController', () => {
  let controller: ExtraServicesController;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      controllers: [ExtraServicesController],
      providers: [
        { provide: ExtraServicesService, useValue: {} },
        { provide: JwtService, useValue: { verifyAsync: jest.fn() } },
      ],
    }).compile();

    controller = module.get<ExtraServicesController>(ExtraServicesController);
  });

  it('should be defined', () => {
    expect(controller).toBeDefined();
  });
});

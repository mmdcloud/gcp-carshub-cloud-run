import { Test, TestingModule } from '@nestjs/testing';
import { JwtService } from '@nestjs/jwt';
import { VehicleOwnersController } from './vehicle-owners.controller';
import { VehicleOwnersService } from './vehicle-owners.service';

describe('VehicleOwnersController', () => {
  let controller: VehicleOwnersController;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      controllers: [VehicleOwnersController],
      providers: [
        { provide: VehicleOwnersService, useValue: {} },
        { provide: JwtService, useValue: { verifyAsync: jest.fn() } },
      ],
    }).compile();

    controller = module.get<VehicleOwnersController>(VehicleOwnersController);
  });

  it('should be defined', () => {
    expect(controller).toBeDefined();
  });
});

import { Test, TestingModule } from '@nestjs/testing';
import { DashboardService } from './dashboard.service';

describe('DashboardService', () => {
  let service: DashboardService;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        DashboardService,
        { provide: 'BUYERS_REPOSITORY', useValue: {} },
        { provide: 'ORDERS_REPOSITORY', useValue: {} },
        { provide: 'INVENTORY_REPOSITORY', useValue: {} },
        { provide: 'BRANDS_REPOSITORY', useValue: {} },
        { provide: 'VEHICLE_MODELS_REPOSITORY', useValue: {} },
        { provide: 'VEHICLE_OWNERS_REPOSITORY', useValue: {} },
      ],
    }).compile();

    service = module.get<DashboardService>(DashboardService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });
});

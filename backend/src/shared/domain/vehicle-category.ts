// Catégories de véhicules du MVP (cadrage, section 7).
export enum VehicleCategory {
  Tricycle = 'TRICYCLE',
  Pickup = 'PICKUP',
  Van = 'VAN',
  Truck3_5T = 'TRUCK_3_5T',
  Truck5T = 'TRUCK_5T',
  Truck10T = 'TRUCK_10T',
}

export const ALL_VEHICLE_CATEGORIES = Object.values(VehicleCategory);

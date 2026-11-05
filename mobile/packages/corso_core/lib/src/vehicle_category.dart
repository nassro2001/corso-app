/// Catégories de véhicules du MVP (cadrage, section 7).
/// Les valeurs `apiValue` doivent rester alignées avec le serveur.
enum VehicleCategory {
  tricycle('TRICYCLE', 'Tricycle cargo', 'jusqu\'à 500 kg'),
  pickup('PICKUP', 'Pick-up / bâché', 'jusqu\'à 1 t'),
  van('VAN', 'Fourgonnette', 'jusqu\'à 1,5 t'),
  truck3_5t('TRUCK_3_5T', 'Camion 3,5 t', 'jusqu\'à 3,5 t'),
  truck5t('TRUCK_5T', 'Camion 5 t', 'jusqu\'à 5 t'),
  truck10t('TRUCK_10T', 'Camion 10 t', 'jusqu\'à 10 t');

  const VehicleCategory(this.apiValue, this.label, this.capacity);

  final String apiValue;
  final String label;
  final String capacity;

  static VehicleCategory fromApi(String value) =>
      VehicleCategory.values.firstWhere((c) => c.apiValue == value);
}

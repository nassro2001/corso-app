/// Statuts d'une course, alignés avec le serveur (module Courses).
enum CourseStatus {
  created('CREATED', 'Créée et payée'),
  searching('SEARCHING', 'Recherche d\'un transporteur'),
  accepted('ACCEPTED', 'Acceptée'),
  enRoute('EN_ROUTE', 'En route'),
  arrivedAtPickup('ARRIVED_AT_PICKUP', 'Arrivé au chargement'),
  loaded('LOADED', 'Chargée'),
  delivered('DELIVERED', 'Livrée'),
  closed('CLOSED', 'Clôturée'),
  cancelled('CANCELLED', 'Annulée'),
  disputed('DISPUTED', 'En litige');

  const CourseStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static CourseStatus fromApi(String value) =>
      CourseStatus.values.firstWhere((s) => s.apiValue == value);
}

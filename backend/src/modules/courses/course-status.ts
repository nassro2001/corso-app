// Statuts d'une course et transitions autorisées (cadrage, section 6).
export enum CourseStatus {
  Created = 'CREATED', // commandée (paiement au chargement)
  Searching = 'SEARCHING', // en attente de la confirmation du transporteur choisi
  Accepted = 'ACCEPTED',
  EnRoute = 'EN_ROUTE',
  ArrivedAtPickup = 'ARRIVED_AT_PICKUP',
  Loaded = 'LOADED', // photo de la marchandise prise
  Delivered = 'DELIVERED', // code à 4 chiffres ou QR code + photo
  Closed = 'CLOSED', // versement et notation
  Cancelled = 'CANCELLED',
  Disputed = 'DISPUTED',
}

const TRANSITIONS: Record<CourseStatus, readonly CourseStatus[]> = {
  [CourseStatus.Created]: [CourseStatus.Searching, CourseStatus.Cancelled],
  [CourseStatus.Searching]: [CourseStatus.Accepted, CourseStatus.Cancelled],
  // Le transporteur peut annuler : la course repart en recherche.
  [CourseStatus.Accepted]: [
    CourseStatus.EnRoute,
    CourseStatus.Searching,
    CourseStatus.Cancelled,
  ],
  [CourseStatus.EnRoute]: [
    CourseStatus.ArrivedAtPickup,
    CourseStatus.Searching,
    CourseStatus.Cancelled,
  ],
  // Plus d'annulation une fois la marchandise chargée.
  [CourseStatus.ArrivedAtPickup]: [CourseStatus.Loaded, CourseStatus.Cancelled],
  [CourseStatus.Loaded]: [CourseStatus.Delivered],
  [CourseStatus.Delivered]: [CourseStatus.Closed, CourseStatus.Disputed],
  [CourseStatus.Disputed]: [CourseStatus.Closed],
  [CourseStatus.Closed]: [],
  [CourseStatus.Cancelled]: [],
};

export function canTransition(from: CourseStatus, to: CourseStatus): boolean {
  return TRANSITIONS[from].includes(to);
}

export function assertTransition(from: CourseStatus, to: CourseStatus): void {
  if (!canTransition(from, to)) {
    throw new Error(`Transition interdite : ${from} → ${to}`);
  }
}

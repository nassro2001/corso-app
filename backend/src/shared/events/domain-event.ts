// Événement métier échangé entre modules. Les modules ne s'appellent jamais
// directement : ils publient et écoutent des événements via DomainEventBus.
export interface DomainEvent<
  TType extends string = string,
  TPayload = unknown,
> {
  readonly type: TType;
  readonly occurredAt: Date;
  readonly payload: TPayload;
}

export type DomainEventHandler<E extends DomainEvent = DomainEvent> = (
  event: E,
) => void | Promise<void>;

export interface DomainEventBus {
  publish(event: DomainEvent): Promise<void>;
  subscribe<E extends DomainEvent>(
    type: E['type'],
    handler: DomainEventHandler<E>,
  ): void;
}

export const DOMAIN_EVENT_BUS = Symbol('DOMAIN_EVENT_BUS');

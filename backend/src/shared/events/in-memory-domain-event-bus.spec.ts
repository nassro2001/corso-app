import { InMemoryDomainEventBus } from './in-memory-domain-event-bus.js';

describe('InMemoryDomainEventBus', () => {
  it('delivers an event to every subscriber of its type only', async () => {
    const bus = new InMemoryDomainEventBus();
    const received: string[] = [];
    bus.subscribe('course.delivered', () => {
      received.push('a');
    });
    bus.subscribe('course.delivered', () => {
      received.push('b');
    });
    bus.subscribe('carrier.validated', () => {
      received.push('other');
    });

    await bus.publish({
      type: 'course.delivered',
      occurredAt: new Date(),
      payload: {},
    });

    expect(received).toEqual(['a', 'b']);
  });

  it('keeps delivering when one subscriber fails', async () => {
    const bus = new InMemoryDomainEventBus();
    let delivered = false;
    bus.subscribe('course.delivered', () => {
      throw new Error('boom');
    });
    bus.subscribe('course.delivered', () => {
      delivered = true;
    });

    await bus.publish({
      type: 'course.delivered',
      occurredAt: new Date(),
      payload: {},
    });

    expect(delivered).toBe(true);
  });
});

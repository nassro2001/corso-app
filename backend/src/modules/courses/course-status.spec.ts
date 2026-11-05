import {
  CourseStatus,
  assertTransition,
  canTransition,
} from './course-status.js';

describe('course status transitions', () => {
  it('allows the normal path from creation to closing', () => {
    const path = [
      CourseStatus.Created,
      CourseStatus.Searching,
      CourseStatus.Accepted,
      CourseStatus.EnRoute,
      CourseStatus.ArrivedAtPickup,
      CourseStatus.Loaded,
      CourseStatus.Delivered,
      CourseStatus.Closed,
    ];
    for (let i = 1; i < path.length; i++) {
      expect(canTransition(path.at(i - 1)!, path.at(i)!)).toBe(true);
    }
  });

  it('sends the course back to searching when the carrier cancels', () => {
    expect(canTransition(CourseStatus.Accepted, CourseStatus.Searching)).toBe(
      true,
    );
    expect(canTransition(CourseStatus.EnRoute, CourseStatus.Searching)).toBe(
      true,
    );
  });

  it('forbids cancelling once the goods are loaded', () => {
    expect(canTransition(CourseStatus.Loaded, CourseStatus.Cancelled)).toBe(
      false,
    );
    expect(canTransition(CourseStatus.Delivered, CourseStatus.Cancelled)).toBe(
      false,
    );
  });

  it('only closes a dispute', () => {
    expect(canTransition(CourseStatus.Delivered, CourseStatus.Disputed)).toBe(
      true,
    );
    expect(canTransition(CourseStatus.Disputed, CourseStatus.Closed)).toBe(
      true,
    );
    expect(canTransition(CourseStatus.Disputed, CourseStatus.Searching)).toBe(
      false,
    );
  });

  it('throws on a forbidden transition', () => {
    expect(() =>
      assertTransition(CourseStatus.Closed, CourseStatus.Searching),
    ).toThrow(/interdite/);
  });
});

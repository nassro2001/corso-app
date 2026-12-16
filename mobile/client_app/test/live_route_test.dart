import 'package:corso_client/src/order/trip.dart';
import 'package:corso_client/src/widgets/live_route.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('progress follows the trip, then the server state', () {
    expect(courseProgress(CourseState.enRoute), lessThan(0.5));
    expect(
      courseProgress(CourseState.enRoute, phase: TripPhase.delivering),
      greaterThan(courseProgress(CourseState.arrivedAtPickup)),
    );
    expect(courseProgress(CourseState.delivered), 1);
  });

  testWidgets('the route keeps moving, and stops with reduced motion', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: corsoTheme(),
        home: const Scaffold(
          body: BreathingBorder(child: LiveRoute(progress: 0.3)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);

    // Réglage du téléphone « Réduire les animations » activé en cours.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
  });
}

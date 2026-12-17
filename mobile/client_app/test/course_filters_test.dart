import 'package:corso_client/src/home/course_filters.dart';
import 'package:corso_client/src/home/courses_tab.dart';
import 'package:corso_client/src/widgets/live_route.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Onglet Courses : statuts, période et recherche.
void main() {
  final now = DateTime(2026, 12, 16, 15);
  final history = sampleCourseHistory(now);
  Course byId(String id) => history.firstWhere((c) => c.id == id);

  group('courseKind', () {
    test('classes the sample history', () {
      final kinds = [for (final c in history) courseKind(c, now: now)];
      expect(kinds, [
        CourseKind.ongoing, // en route
        CourseKind.scheduled, // chargement dans deux jours
        CourseKind.delivered, // terminée
        CourseKind.delivered, // livrée
        CourseKind.other, // annulée
        CourseKind.delivered,
      ]);
    });

    test('a course delivered on this phone counts as delivered', () {
      expect(
        courseKind(byId('demo-1'), now: now, deliveredHere: true),
        CourseKind.delivered,
      );
    });

    test('a scheduled course whose time has passed is ongoing', () {
      expect(
        courseKind(byId('demo-2'), now: now.add(const Duration(days: 3))),
        CourseKind.ongoing,
      );
    });
  });

  group('courseMatches', () {
    test('finds carrier, place and area, ignoring case and accents', () {
      expect(courseMatches(byId('demo-2'), 'bouake'), isTrue);
      expect(courseMatches(byId('demo-2'), 'BAMBA'), isTrue);
      expect(courseMatches(byId('demo-3'), 'cocody ibrahim'), isTrue);
      expect(courseMatches(byId('demo-3'), 'cocody bamba'), isFalse);
    });

    test('finds a price written with or without spaces', () {
      expect(courseMatches(byId('demo-2'), '180000'), isTrue);
      expect(courseMatches(byId('demo-2'), '180 000'), isTrue);
      expect(courseMatches(byId('demo-2'), '45 000'), isFalse);
    });

    test('finds the delivery code and the vehicle', () {
      final c = byId('demo-4');
      expect(courseMatches(c, c.deliveryCode), isTrue);
      expect(courseMatches(c, 'camion'), isTrue);
    });
  });

  group('DateFilter', () {
    test('7 derniers jours includes today and 6 days before', () {
      final f = DateFilter.preset(DatePreset.week, now);
      expect(f.includes(now), isTrue);
      expect(f.includes(now.subtract(const Duration(days: 6))), isTrue);
      expect(f.includes(now.subtract(const Duration(days: 7))), isFalse);
    });

    test('a custom range is labelled with its days', () {
      final f = DateFilter.range(DateTime(2026, 12, 3), DateTime(2026, 12, 12));
      expect(f.label, '3 – 12 déc.');
      expect(f.includes(DateTime(2026, 12, 12, 23, 59)), isTrue);
      expect(f.includes(DateTime(2026, 12, 13)), isFalse);
    });
  });

  test('month titles', () {
    expect(monthTitle(DateTime(2026, 12, 2), now), 'Ce mois-ci');
    expect(monthTitle(DateTime(2026, 11, 2), now), 'Novembre');
    expect(monthTitle(DateTime(2025, 11, 2), now), 'Novembre 2025');
  });

  group('CoursesTab', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: corsoTheme(),
          // Course en cours animée en boucle : animations réduites pour
          // que pumpAndSettle aboutisse.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: CoursesTab(
              courses: FakeCourseService(
                initial: sampleCourseHistory(DateTime.now()),
              ),
              bottomInset: 100,
              onOrder: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder card(String id) => find.byKey(Key('course-$id'));

    testWidgets('scope chips show counts and filter the list', (tester) async {
      await open(tester);
      expect(find.bySemanticsLabel('Toutes, 6 courses'), findsOneWidget);
      expect(find.bySemanticsLabel('En cours, 1 course'), findsOneWidget);
      expect(find.bySemanticsLabel('Programmées, 1 course'), findsOneWidget);
      expect(find.bySemanticsLabel('Livrées, 3 courses'), findsOneWidget);

      await tester.tap(find.byKey(const Key('scope-delivered')));
      await tester.pumpAndSettle();
      expect(card('demo-1'), findsNothing);
      expect(card('demo-2'), findsNothing);
      expect(card('demo-3'), findsOneWidget);

      await tester.tap(find.byKey(const Key('scope-scheduled')));
      await tester.pumpAndSettle();
      expect(card('demo-2'), findsOneWidget);
      expect(find.text('Programmée'), findsOneWidget);
    });

    testWidgets('search narrows the list and can be cleared', (tester) async {
      await open(tester);
      await tester.enterText(find.byKey(const Key('courses-search')), 'koffi');
      await tester.pumpAndSettle();
      expect(card('demo-1'), findsOneWidget);
      expect(card('demo-4'), findsOneWidget);
      expect(card('demo-3'), findsNothing);
      expect(find.text('2 résultats'), findsOneWidget);
      expect(find.bySemanticsLabel('Toutes, 2 courses'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('courses-search')), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Aucune course trouvée'), findsOneWidget);
      await tester.tap(find.byKey(const Key('courses-clear-filters')));
      await tester.pumpAndSettle();
      expect(card('demo-2'), findsOneWidget);
    });

    testWidgets('date sheet keeps only the period', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('courses-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date-week')));
      await tester.pumpAndSettle();
      expect(find.text('2 résultats · 7 derniers jours'), findsOneWidget);
      expect(card('demo-5'), findsNothing);
      expect(card('demo-6'), findsNothing);

      await tester.tap(find.byKey(const Key('courses-clear')));
      await tester.pumpAndSettle();
      expect(find.textContaining('résultat'), findsNothing);
    });

    testWidgets('the copy icon puts the delivery code on the clipboard', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await open(tester);
      final code = sampleCourseHistory(DateTime.now()).first.deliveryCode;
      await tester.tap(find.byKey(const Key('copy-delivery-code')).first);
      await tester.pump();
      expect(copied, code);
      expect(find.byTooltip('Code copié'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.byTooltip('Code copié'), findsNothing);
    });

    testWidgets('only the ongoing course shows the live route', (tester) async {
      await open(tester);
      expect(find.byType(LiveRoute), findsOneWidget);
      expect(
        find.descendant(of: card('demo-1'), matching: find.byType(LiveRoute)),
        findsOneWidget,
      );
    });

    testWidgets('an empty scope offers to show everything', (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: corsoTheme(),
          // Course en cours animée en boucle : animations réduites pour
          // que pumpAndSettle aboutisse.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: CoursesTab(
              courses: FakeCourseService(
                initial: [sampleCourseHistory(DateTime.now())[2]],
              ),
              bottomInset: 100,
              onOrder: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scope-scheduled')));
      await tester.pumpAndSettle();
      expect(find.text('Aucune course programmée'), findsOneWidget);
      await tester.tap(find.byKey(const Key('courses-show-all')));
      await tester.pumpAndSettle();
      expect(card('demo-3'), findsOneWidget);
    });
  });
}

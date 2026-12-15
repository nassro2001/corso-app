import 'dart:convert';
import 'dart:typed_data';

import 'package:corso_client/src/order/goods_photos.dart';
import 'package:corso_client/src/order/goods_screen.dart';
import 'package:corso_client/src/order/order_draft.dart';
import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// PNG de 1 × 1 pixel.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FailingCourses extends FakeCourseService {
  @override
  Future<String> uploadPhoto(
    Uint8List bytes, {
    String contentType = 'image/jpeg',
  }) async => throw const ApiException.network();
}

void main() {
  Future<OrderDraft> open(
    WidgetTester tester,
    CourseService courses, {
    int photos = 1,
  }) async {
    final draft = OrderDraft();
    await tester.pumpWidget(
      MaterialApp(
        theme: corsoTheme(),
        home: GoodsScreen(
          draft: draft,
          courses: courses,
          photoPicker: (context, max) async =>
              List.filled(photos < max ? photos : max, png),
        ),
      ),
    );
    final add = find.byKey(const Key('add-goods-photo'));
    await tester.scrollUntilVisible(add, 200);
    return draft;
  }

  testWidgets('a photo is sent as soon as it is added, and can be removed', (
    tester,
  ) async {
    final courses = FakeCourseService();
    final draft = await open(tester, courses);
    await tester.tap(find.byKey(const Key('add-goods-photo')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('goods-photo-0')), findsOneWidget);
    expect(draft.photoIds, ['photo-1']);
    expect(await courses.photo('photo-1'), png);

    await tester.tap(find.byKey(const Key('remove-goods-photo-1')));
    await tester.pumpAndSettle();
    expect(draft.photos, isEmpty);
  });

  testWidgets('no more than 4 photos', (tester) async {
    final draft = await open(tester, FakeCourseService(), photos: 6);
    await tester.tap(find.byKey(const Key('add-goods-photo')));
    await tester.pumpAndSettle();
    expect(draft.photos, hasLength(4));
    expect(find.byKey(const Key('add-goods-photo')), findsNothing);
  });

  testWidgets('a failed upload is not sent with the order', (tester) async {
    final draft = await open(tester, _FailingCourses());
    await tester.tap(find.byKey(const Key('add-goods-photo')));
    await tester.pumpAndSettle();
    expect(draft.photos.single.failed, isTrue);
    expect(draft.photoIds, isEmpty);
    expect(
      find.bySemanticsLabel('Envoi raté : renvoyer la photo 1'),
      findsOneWidget,
    );
  });

  test('only JPEG, PNG and WebP are accepted', () {
    expect(photoContentType(png), 'image/png');
    expect(
      photoContentType(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])),
      'image/jpeg',
    );
    expect(photoContentType(Uint8List.fromList(utf8.encode('ftypheic'))), null);
  });

  // Le picker par défaut est celui du système : jamais appelé en test.
  test('the system picker is the default', () {
    expect(
      GoodsScreen(
        draft: OrderDraft(),
        courses: FakeCourseService(),
      ).photoPicker,
      systemPhotoPicker,
    );
  });
}

// Génère les icônes et l'image de démarrage à partir de la marque CORSO.
//
// À relancer seulement si le logo change :
//   flutter test tool/generate_app_icons_test.dart
//
// (Placé hors de test/ pour ne pas tourner avec les tests normaux.)
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:corso_core/corso_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _res = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';

const _densities = {
  'mdpi': 1.0,
  'hdpi': 1.5,
  'xhdpi': 2.0,
  'xxhdpi': 3.0,
  'xxxhdpi': 4.0,
};

void main() {
  testWidgets('generate app icons', (tester) async {
    await tester.runAsync(() async {
      // Android, icône classique (48 dp) : carré orange arrondi.
      for (final e in _densities.entries) {
        await _write(
          '$_res/mipmap-${e.key}/ic_launcher.png',
          (48 * e.value).round(),
          (canvas, s) => _mark(canvas, s, tile: true),
        );
      }

      // Android 8+, icône adaptative (108 dp) : la marque seule, dans la
      // zone sûre de 66 dp ; le fond orange vient de colors.xml.
      for (final e in _densities.entries) {
        await _write(
          '$_res/mipmap-${e.key}/ic_launcher_foreground.png',
          (108 * e.value).round(),
          (canvas, s) => _markInset(canvas, s, 0.72),
        );
      }

      // Android 12+, icône de l'écran de démarrage (240 dp, cercle de 160 dp).
      await _write(
        '$_res/drawable-xxxhdpi/splash_icon.png',
        960,
        (canvas, s) => _markInset(canvas, s, 0.62),
      );

      // iOS : carrés pleins, sans transparence (exigé par l'App Store).
      final contents = File('$_ios/Contents.json').readAsStringSync();
      final images = RegExp(
        r'"size"\s*:\s*"([\d.]+)x[\d.]+"[^}]*?"filename"\s*:\s*"([^"]+)"[^}]*?"scale"\s*:\s*"(\d)x"',
      ).allMatches(contents);
      for (final m in images) {
        final px = (double.parse(m[1]!) * int.parse(m[3]!)).round();
        await _write('$_ios/${m[2]}', px, (canvas, s) {
          canvas.drawRect(Offset.zero & s, Paint()..color = CorsoColors.orange);
          _markInset(canvas, s, 0.92);
        }, opaque: true);
      }
    });
  });
}

void _mark(Canvas canvas, Size size, {required bool tile}) {
  CorsoMarkPainter(withTile: tile, withRoadHighlight: true).paint(canvas, size);
}

/// La marque, centrée, occupant [ratio] du côté.
void _markInset(Canvas canvas, Size size, double ratio) {
  final side = size.width * ratio;
  canvas.save();
  // La marque est un peu décalée à droite dans son repère (centre x ≈ 57).
  canvas.translate(
    (size.width - side) / 2 + side * 0.03,
    (size.height - side) / 2,
  );
  _mark(canvas, Size.square(side), tile: false);
  canvas.restore();
}

Future<void> _write(
  String path,
  int px,
  void Function(Canvas, Size) draw, {
  bool opaque = false,
}) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), Size.square(px.toDouble()));
  final image = await recorder.endRecording().toImage(px, px);
  final Uint8List bytes;
  if (opaque) {
    final rgba = (await image.toByteData())!.buffer.asUint8List();
    bytes = _encodeRgbPng(rgba, px, px);
  } else {
    bytes = (await image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
  }
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
}

/// PNG RGB 8 bits (sans canal alpha).
Uint8List _encodeRgbPng(Uint8List rgba, int w, int h) {
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.addByte(0);
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      raw.add([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  Uint8List chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    final out = BytesBuilder()
      ..add(_u32(data.length))
      ..add(body)
      ..add(_u32(_crc(body)));
    return out.toBytes();
  }

  final header = [..._u32(w), ..._u32(h), 8, 2, 0, 0, 0];
  return (BytesBuilder()
        ..add([137, 80, 78, 71, 13, 10, 26, 10])
        ..add(chunk('IHDR', header))
        ..add(chunk('IDAT', ZLibCodec().encode(raw.toBytes())))
        ..add(chunk('IEND', const [])))
      .toBytes();
}

List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];

int _crc(List<int> bytes) {
  var c = 0xffffffff;
  for (final b in bytes) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = c & 1 != 0 ? 0xedb88320 ^ (c >> 1) : c >> 1;
    }
  }
  return c ^ 0xffffffff;
}

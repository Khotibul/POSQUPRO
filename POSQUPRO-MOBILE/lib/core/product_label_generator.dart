import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Membuat foto produk berteks langsung di perangkat.
///
/// Dipakai sebagai pengganti endpoint server yang membutuhkan ekstensi GD,
/// sehingga fitur generate tetap berjalan di Android tanpa konfigurasi server.
class ProductLabelGenerator {
  static const int _maxDimension = 1080;

  static Future<Uint8List> generate({
    required Uint8List imageBytes,
    required String text,
  }) async {
    if (imageBytes.isEmpty) {
      throw ArgumentError('Foto produk kosong.');
    }

    final codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    final source = frame.image;

    try {
      final scale = math.min(
        1.0,
        _maxDimension / math.max(source.width, source.height),
      );
      final width = math.max(1, (source.width * scale).round());
      final height = math.max(1, (source.height * scale).round());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      );

      canvas.drawImageRect(
        source,
        Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      _drawBanner(canvas, width, height, text);

      final picture = recorder.endRecording();
      final rendered = await picture.toImage(width, height);
      try {
        final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) {
          throw StateError('Gagal membuat gambar label.');
        }
        return data.buffer.asUint8List();
      } finally {
        rendered.dispose();
      }
    } finally {
      source.dispose();
      codec.dispose();
    }
  }

  static void _drawBanner(Canvas canvas, int width, int height, String text) {
    final label = text.trim().isEmpty ? 'Produk' : text.trim();
    final bannerHeight =
        (height * 0.24).clamp(height * 0.16, height * 0.42).toDouble();
    final top = height - bannerHeight;

    canvas.drawRect(
      Rect.fromLTWH(0, top, width.toDouble(), bannerHeight),
      Paint()..color = const Color(0xB3000000),
    );

    final maxTextWidth = width * 0.88;
    final maxFontSize = math.max(12.0, height * 0.065);
    final minFontSize = math.max(11.0, height * 0.018);

    TextPainter? selected;
    for (var step = 0; step <= 40; step++) {
      final fontSize = maxFontSize - ((maxFontSize - minFontSize) * step / 40);
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            height: 1.2,
            shadows: const [
              Shadow(
                  color: Color(0x99000000),
                  blurRadius: 4,
                  offset: Offset(0, 1)),
            ],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 3,
        ellipsis: '…',
      )..layout(maxWidth: maxTextWidth);

      if (painter.height <= bannerHeight * 0.78) {
        selected = painter;
        break;
      }
      painter.dispose();
    }

    selected ??= TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: Colors.white,
          fontSize: minFontSize,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '…',
    )..layout(maxWidth: maxTextWidth);

    selected.paint(
      canvas,
      Offset((width - selected.width) / 2,
          top + (bannerHeight - selected.height) / 2),
    );
    selected.dispose();
  }
}

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Captures a [RepaintBoundary] at crisp 3.0x resolution and hands PNG bytes
/// to Android's native `MethodChannel('lingo_ai/victory_share')` for zero-dep
/// MediaStore gallery saving and 1-tap Zalo/Facebook Share Sheet.
class VictoryCardExporter {
  static const MethodChannel _channel = MethodChannel('lingo_ai/victory_share');

  static Future<Uint8List?> capturePng(
    GlobalKey boundaryKey, {
    double pixelRatio = 3.0,
  }) async {
    final renderObj = boundaryKey.currentContext?.findRenderObject();
    if (renderObj is! RenderRepaintBoundary) return null;
    final image = await renderObj.toImage(pixelRatio: pixelRatio);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  static Future<bool> saveToGallery({
    required Uint8List pngBytes,
    required String fileName,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('saveImageToGallery', {
        'bytes': pngBytes,
        'fileName': fileName,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> shareImage({
    required Uint8List pngBytes,
    required String fileName,
    required String shareText,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('shareImage', {
        'bytes': pngBytes,
        'fileName': fileName,
        'text': shareText,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    }
  }
}

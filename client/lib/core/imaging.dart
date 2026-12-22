/// Bounded image decoding, icon canvas normalization and preview rendering.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'models.dart';

const double _areaFilterRatio = 3.5;

ConversionException _sourceImageError(String name, String detail) =>
    ConversionException('source_format', '图像“$name”损坏或无法安全解码：$detail');

/// Decode only the first frame after checking declared dimensions.
img.Image decodeRgba(
  Uint8List bytes, {
  required String name,
  bool keepAlpha = true,
}) {
  try {
    final decoder = img.findDecoderForData(bytes);
    if (decoder == null) throw _sourceImageError(name, '无法识别图片格式');
    final info = decoder.startDecode(bytes);
    if (info == null) throw _sourceImageError(name, '无法读取图片头');
    final width = info.width;
    final height = info.height;
    if (width <= 0 ||
        height <= 0 ||
        math.max(width, height) > LocalEngineLimits.maxSourceDimension ||
        width * height > LocalEngineLimits.maxSourcePixels) {
      throw ConversionException(
        'source_format',
        '图像“$name”的尺寸 $width×$height 超过安全限制。',
      );
    }
    final decoded = decoder.decode(bytes, frame: 0);
    if (decoded == null) throw _sourceImageError(name, '图片内容为空');
    if (decoded.format == img.Format.uint8 &&
        decoded.numChannels == (keepAlpha ? 4 : 3)) {
      return decoded;
    }
    return decoded.convert(
      format: img.Format.uint8,
      numChannels: keepAlpha ? 4 : 3,
    );
  } on ConversionException {
    rethrow;
  } catch (error) {
    throw _sourceImageError(name, error.toString());
  }
}

({int width, int height}) imageDimensions(
  Uint8List bytes, {
  required String name,
}) {
  try {
    final decoder = img.findDecoderForData(bytes);
    if (decoder == null) throw _sourceImageError(name, '无法识别图片格式');
    final info = decoder.startDecode(bytes);
    if (info == null) throw _sourceImageError(name, '无法读取图片头');
    return (width: info.width, height: info.height);
  } on ConversionException {
    rethrow;
  } catch (error) {
    throw _sourceImageError(name, error.toString());
  }
}

bool _hasTransparency(img.Image image) {
  for (final pixel in image) {
    if (pixel.a < 255) return true;
  }
  return false;
}

img.Image _premultiplyAlpha(img.Image source) {
  final working = source.hasPalette
      ? source.convert(
          format: img.Format.uint8,
          numChannels: 4,
          withPalette: false,
        )
      : source;
  final image = img.Image.from(working);
  for (final pixel in image) {
    final alpha = pixel.a.toInt();
    if (alpha == 255) continue;
    if (alpha == 0) {
      image.setPixelRgba(pixel.x, pixel.y, 0, 0, 0, 0);
      continue;
    }
    image.setPixelRgba(
      pixel.x,
      pixel.y,
      (pixel.r * alpha / 255).round(),
      (pixel.g * alpha / 255).round(),
      (pixel.b * alpha / 255).round(),
      alpha,
    );
  }
  return image;
}

img.Image _unpremultiplyAlpha(img.Image image) {
  for (final pixel in image) {
    final alpha = pixel.a.toInt();
    if (alpha == 255) continue;
    if (alpha == 0) {
      image.setPixelRgba(pixel.x, pixel.y, 0, 0, 0, 0);
      continue;
    }
    final scale = 255 / alpha;
    image.setPixelRgba(
      pixel.x,
      pixel.y,
      (pixel.r * scale).clamp(0, 255).round(),
      (pixel.g * scale).clamp(0, 255).round(),
      (pixel.b * scale).clamp(0, 255).round(),
      alpha,
    );
  }
  return image;
}

img.Image _fitIcon(img.Image icon, int contentSize) {
  final longest = math.max(icon.width, icon.height);
  if (longest <= contentSize) return icon;
  final scale = contentSize / longest;
  final width = math.max(1, (icon.width * scale).round());
  final height = math.max(1, (icon.height * scale).round());
  final interpolation = longest / contentSize >= _areaFilterRatio
      ? img.Interpolation.average
      : img.Interpolation.cubic;
  // Resampling straight-alpha RGBA averages hidden RGB of transparent pixels
  // into visible edges, producing dark halos. Filter premultiplied colors and
  // restore straight alpha only after the resize.
  final resizable = _hasTransparency(icon) ? _premultiplyAlpha(icon) : icon;
  final resized = img.copyResize(
    resizable,
    width: width,
    height: height,
    interpolation: interpolation,
  );
  return _hasTransparency(resized) ? _unpremultiplyAlpha(resized) : resized;
}

Uint8List normalizeIconToPng(
  Uint8List sourceBytes, {
  required String sourceName,
  int canvasSize = 192,
  int contentSize = 172,
  List<int> background = const [0, 0, 0, 0],
}) {
  if (canvasSize <= 0 ||
      contentSize <= 0 ||
      contentSize > canvasSize ||
      background.length != 4) {
    throw ConversionException(
      'invalid_request',
      '非法画布配置：canvas=$canvasSize, content=$contentSize。',
    );
  }
  var icon = decodeRgba(sourceBytes, name: sourceName);
  icon = _fitIcon(icon, contentSize);
  final canvas = img.Image(
    width: canvasSize,
    height: canvasSize,
    format: img.Format.uint8,
    numChannels: 4,
  );
  img.fill(
    canvas,
    color: img.ColorRgba8(
      background[0],
      background[1],
      background[2],
      background[3],
    ),
  );
  final offsetX = (canvasSize - icon.width) ~/ 2;
  final offsetY = (canvasSize - icon.height) ~/ 2;
  img.compositeImage(
    canvas,
    icon,
    dstX: offsetX,
    dstY: offsetY,
    blend: img.BlendMode.alpha,
  );
  return img.encodePng(canvas, level: 6);
}

/// Bounds of pixels with non-zero alpha as (left, top, right, bottom), with the
/// right/bottom edges exclusive, mirroring Pillow's `getbbox()`.
({int left, int top, int right, int bottom})? alphaBoundingBox(
  img.Image image,
) {
  var left = image.width;
  var top = image.height;
  var right = -1;
  var bottom = -1;
  for (final pixel in image) {
    if (pixel.a <= 0) continue;
    if (pixel.x < left) left = pixel.x;
    if (pixel.y < top) top = pixel.y;
    if (pixel.x > right) right = pixel.x;
    if (pixel.y > bottom) bottom = pixel.y;
  }
  if (right < 0) return null;
  return (left: left, top: top, right: right + 1, bottom: bottom + 1);
}

int _hexChannel(String hex, int start) =>
    int.parse(hex.substring(start, start + 2), radix: 16);

void renderGrid({
  required List<String> iconPaths,
  required String destination,
  required int width,
  required int height,
  required int columns,
  required int rows,
  required int iconSize,
  int start = 0,
  String background = '#FFFFFF',
}) {
  if (width <= 0 || height <= 0 || columns <= 0 || rows <= 0 || iconSize <= 0) {
    throw const ConversionException('configuration', '预览图配置必须为正数。');
  }
  final hex = background.replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) {
    throw ConversionException('configuration', '预览背景色无效：$background');
  }
  final canvas = img.Image(
    width: width,
    height: height,
    format: img.Format.uint8,
    numChannels: 3,
  );
  img.fill(
    canvas,
    color: img.ColorRgb8(
      _hexChannel(hex, 0),
      _hexChannel(hex, 2),
      _hexChannel(hex, 4),
    ),
  );
  final cellWidth = width / columns;
  final cellHeight = height / rows;
  final end = math.min(start + columns * rows, iconPaths.length);
  for (var offset = 0; offset < end - start; offset++) {
    final path = iconPaths[start + offset];
    final name = p.basename(path);
    var icon = decodeRgba(File(path).readAsBytesSync(), name: name);
    icon = _fitIcon(icon, iconSize);
    final column = offset % columns;
    final row = offset ~/ columns;
    final x = (column * cellWidth + (cellWidth - icon.width) / 2).round();
    final y = (row * cellHeight + (cellHeight - icon.height) / 2).round();
    img.compositeImage(
      canvas,
      icon,
      dstX: x,
      dstY: y,
      blend: img.BlendMode.alpha,
    );
  }
  final encoded = img.encodeJpg(canvas, quality: 94);
  final target = File(destination);
  target.parent.createSync(recursive: true);
  target.writeAsBytesSync(encoded, flush: true);
}

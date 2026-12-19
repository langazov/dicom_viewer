import 'dart:typed_data';

class SliceDisplayBuffer {
  const SliceDisplayBuffer({
    required this.width,
    required this.height,
    required this.rgba,
    this.isGray = false,
  });

  final int width;
  final int height;
  final Uint8List rgba;

  /// True when R, G and B are known to be equal for every pixel, which lets
  /// image filters process one channel instead of three.
  final bool isGray;
}

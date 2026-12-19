import 'dart:typed_data';

import 'package:dicom_viewer/dicom/pixel/decoded_slice.dart';
import 'package:dicom_viewer/viewer/rendering/image_filter_settings.dart';
import 'package:dicom_viewer/viewer/rendering/image_filters.dart';
import 'package:dicom_viewer/viewer/rendering/slice_display_buffer.dart';
import 'package:dicom_viewer/viewer/rendering/slice_render_settings.dart';
import 'package:dicom_viewer/viewer/rendering/window_level.dart';

class SliceDisplayMapper {
  const SliceDisplayMapper();

  SliceDisplayBuffer mapToRgba({
    required DecodedSlice slice,
    required WindowLevel windowLevel,
    required bool invert,
    double contrast = 1,
    double brightness = 0,
    ImageFilterMode filterMode = ImageFilterMode.none,
    int bilateralRadius = 2,
    double bilateralSigma = 0.12,
    double sharpenAmount = 0.35,
    int anisotropicIterations = 5,
    double anisotropicKappa = 25.0,
    double edgeUpscaleStrength = 1.0,
  }) {
    final settings = SliceRenderSettings(
      windowCenter: windowLevel.center,
      windowWidth: windowLevel.width,
      invert: invert,
      contrast: contrast,
      brightness: brightness,
      filterMode: filterMode,
      bilateralRadius: bilateralRadius,
      bilateralSigma: bilateralSigma,
      sharpenAmount: sharpenAmount,
      anisotropicIterations: anisotropicIterations,
      anisotropicKappa: anisotropicKappa,
      edgeUpscaleStrength: edgeUpscaleStrength,
    );
    return applyImageFilter(mapUnfiltered(slice, settings), settings);
  }

  /// Applies window/level, inversion, contrast and brightness only.
  SliceDisplayBuffer mapUnfiltered(
    DecodedSlice slice,
    SliceRenderSettings settings,
  ) {
    return slice.isColor
        ? _mapColor(slice, settings)
        : _mapGrayscale(slice, settings);
  }

  SliceDisplayBuffer _mapGrayscale(
    DecodedSlice slice,
    SliceRenderSettings settings,
  ) {
    final values = slice.values;
    // Every supported platform is little-endian, so 0xAABBGGRR is RGBA.
    final pixels = Uint32List(slice.width * slice.height);
    final low = settings.windowCenter - settings.windowWidth / 2;
    final high = settings.windowCenter + settings.windowWidth / 2;
    final range = high - low;
    final invert = settings.invert;
    final contrast = settings.contrast;
    final brightness = settings.brightness;

    for (var i = 0; i < pixels.length; i += 1) {
      final value = values[i];
      var level = value <= low
          ? 0.0
          : value >= high
          ? 1.0
          : (value - low) / range;
      if (invert) {
        level = 1 - level;
      }
      level = (level - 0.5) * contrast + 0.5 + brightness;
      final gray = level <= 0
          ? 0
          : level >= 1
          ? 255
          // Equivalent to round() for positive values, but much cheaper.
          : (level * 255 + 0.5).toInt();
      pixels[i] = 0xFF000000 | gray * 0x010101;
    }
    return SliceDisplayBuffer(
      width: slice.width,
      height: slice.height,
      rgba: pixels.buffer.asUint8List(),
      isGray: true,
    );
  }

  SliceDisplayBuffer _mapColor(
    DecodedSlice slice,
    SliceRenderSettings settings,
  ) {
    final values = slice.values;
    final pixelCount = slice.width * slice.height;
    final output = Uint8List(pixelCount * 4);
    final channels = slice.channels;
    for (var i = 0; i < pixelCount; i += 1) {
      final base = i * channels;
      final offset = i * 4;
      output[offset] = _mapColorChannel(values[base], settings);
      output[offset + 1] = _mapColorChannel(values[base + 1], settings);
      output[offset + 2] = _mapColorChannel(values[base + 2], settings);
      output[offset + 3] = 255;
    }
    return SliceDisplayBuffer(
      width: slice.width,
      height: slice.height,
      rgba: output,
    );
  }

  int _mapColorChannel(double value, SliceRenderSettings settings) {
    final level = (settings.invert ? 255 - value : value) / 255;
    final adjusted =
        (level - 0.5) * settings.contrast + 0.5 + settings.brightness;
    if (adjusted <= 0) return 0;
    if (adjusted >= 1) return 255;
    return (adjusted * 255 + 0.5).toInt();
  }
}

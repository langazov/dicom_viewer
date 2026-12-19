import 'dart:math';
import 'dart:typed_data';

import 'package:dicom_viewer/viewer/rendering/image_filter_settings.dart';
import 'package:dicom_viewer/viewer/rendering/slice_display_buffer.dart';
import 'package:dicom_viewer/viewer/rendering/slice_render_settings.dart';

/// Applies the filter selected in [settings] to an already windowed image.
///
/// Filters run on separate 8-bit planes: one for grayscale images, three for
/// color. This is slow enough to belong in a background isolate.
SliceDisplayBuffer applyImageFilter(
  SliceDisplayBuffer source,
  SliceRenderSettings settings,
) {
  if (settings.filterMode == ImageFilterMode.none) {
    return source;
  }
  final filter = _PlaneFilter(source.width, source.height);
  final planes = _split(source);
  final output = switch (settings.filterMode) {
    ImageFilterMode.none => planes,
    ImageFilterMode.bilateral => filter.bilateral(
      planes,
      radius: settings.bilateralRadius,
      sigmaRange: settings.bilateralSigma,
    ),
    ImageFilterMode.sharpen => [
      for (final plane in planes)
        filter.unsharpMask(plane, settings.sharpenAmount),
    ],
    ImageFilterMode.bilateralSharpen => [
      for (final plane in filter.bilateral(
        planes,
        radius: settings.bilateralRadius,
        sigmaRange: settings.bilateralSigma,
      ))
        filter.unsharpMask(plane, settings.sharpenAmount),
    ],
    ImageFilterMode.anisotropicDiffusion => [
      for (final plane in planes)
        filter.anisotropicDiffusion(
          plane,
          iterations: settings.anisotropicIterations,
          kappa: settings.anisotropicKappa,
        ),
    ],
    ImageFilterMode.edgeAwareUpscale => filter.edgeAwareUpscale(
      planes,
      strength: settings.edgeUpscaleStrength,
    ),
  };
  return _merge(source, output);
}

List<Uint8List> _split(SliceDisplayBuffer source) {
  final rgba = source.rgba;
  final length = source.width * source.height;
  return [
    for (var c = 0; c < (source.isGray ? 1 : 3); c += 1)
      _extractPlane(rgba, length, c),
  ];
}

Uint8List _extractPlane(Uint8List rgba, int length, int channel) {
  final plane = Uint8List(length);
  for (var i = 0, o = channel; i < length; i += 1, o += 4) {
    plane[i] = rgba[o];
  }
  return plane;
}

SliceDisplayBuffer _merge(SliceDisplayBuffer source, List<Uint8List> planes) {
  final red = planes[0];
  final green = planes.length == 1 ? red : planes[1];
  final blue = planes.length == 1 ? red : planes[2];
  final rgba = Uint8List(source.rgba.length);
  for (var i = 0, o = 0; i < red.length; i += 1, o += 4) {
    rgba[o] = red[i];
    rgba[o + 1] = green[i];
    rgba[o + 2] = blue[i];
    rgba[o + 3] = source.rgba[o + 3];
  }
  return SliceDisplayBuffer(
    width: source.width,
    height: source.height,
    rgba: rgba,
    isGray: source.isGray,
  );
}

int _toByte(double value) {
  final rounded = value.round();
  return rounded < 0 ? 0 : (rounded > 255 ? 255 : rounded);
}

class _PlaneFilter {
  _PlaneFilter(this.width, this.height);

  final int width;
  final int height;

  /// Maps `i + margin` to `i` clamped to `[0, extent)`, so that neighbour
  /// lookups replicate the border without clamping in inner loops.
  Int32List _clampedIndices(int extent, int margin) {
    final indices = Int32List(extent + margin * 2);
    for (var i = 0; i < indices.length; i += 1) {
      indices[i] = (i - margin).clamp(0, extent - 1);
    }
    return indices;
  }

  List<Uint8List> bilateral(
    List<Uint8List> planes, {
    required int radius,
    required double sigmaRange,
  }) {
    final r = radius.clamp(1, 4);
    final rangeSigma = sigmaRange.clamp(0.02, 0.35) * 255;
    final spatialSigma = max(0.5, r / 2);
    final spatialDenominator = 2 * spatialSigma * spatialSigma;
    final rangeDenominator = 2 * rangeSigma * rangeSigma;
    final size = r * 2 + 1;
    final spatial = Float64List(size * size);
    for (var dy = -r; dy <= r; dy += 1) {
      for (var dx = -r; dx <= r; dx += 1) {
        spatial[(dy + r) * size + dx + r] = exp(
          -(dx * dx + dy * dy) / spatialDenominator,
        );
      }
    }
    final columns = _clampedIndices(width, r);
    final rows = _clampedIndices(height, r);

    if (planes.length == 1) {
      // Gray levels are integers, so every range weight can be tabulated.
      final range = Float64List(256);
      for (var d = 0; d < 256; d += 1) {
        range[d] = exp(-(d * d) / rangeDenominator);
      }
      final source = planes[0];
      final output = Uint8List(source.length);
      for (var y = 0; y < height; y += 1) {
        for (var x = 0; x < width; x += 1) {
          final center = source[y * width + x];
          var sum = 0.0;
          var total = 0.0;
          var k = 0;
          for (var j = 0; j < size; j += 1) {
            final row = rows[y + j] * width;
            for (var i = 0; i < size; i += 1) {
              final value = source[row + columns[x + i]];
              final weight = spatial[k] * range[(value - center).abs()];
              k += 1;
              sum += value * weight;
              total += weight;
            }
          }
          output[y * width + x] = _toByte(sum / total);
        }
      }
      return [output];
    }

    final red = planes[0];
    final green = planes[1];
    final blue = planes[2];
    final luminance = _luminance(planes);
    final outputs = [for (final p in planes) Uint8List(p.length)];
    for (var y = 0; y < height; y += 1) {
      for (var x = 0; x < width; x += 1) {
        final at = y * width + x;
        final center = luminance[at];
        var sumRed = 0.0;
        var sumGreen = 0.0;
        var sumBlue = 0.0;
        var total = 0.0;
        var k = 0;
        for (var j = 0; j < size; j += 1) {
          final row = rows[y + j] * width;
          for (var i = 0; i < size; i += 1) {
            final from = row + columns[x + i];
            final delta = luminance[from] - center;
            final weight =
                spatial[k] * exp(-(delta * delta) / rangeDenominator);
            k += 1;
            sumRed += red[from] * weight;
            sumGreen += green[from] * weight;
            sumBlue += blue[from] * weight;
            total += weight;
          }
        }
        outputs[0][at] = _toByte(sumRed / total);
        outputs[1][at] = _toByte(sumGreen / total);
        outputs[2][at] = _toByte(sumBlue / total);
      }
    }
    return outputs;
  }

  Uint8List unsharpMask(Uint8List source, double amount) {
    final strength = amount.clamp(0, 1.5).toDouble();
    final sums = _boxSum3x3(source);
    final output = Uint8List(source.length);
    for (var i = 0; i < source.length; i += 1) {
      final value = source[i];
      final blur = (sums[i] / 9).round();
      output[i] = _toByte(value + (value - blur) * strength);
    }
    return output;
  }

  /// Sum of each pixel's 3x3 neighbourhood, with replicated borders.
  Int32List _boxSum3x3(Uint8List source) {
    final columns = _clampedIndices(width, 1);
    final rows = _clampedIndices(height, 1);
    final horizontal = Int32List(source.length);
    for (var y = 0; y < height; y += 1) {
      final row = y * width;
      for (var x = 0; x < width; x += 1) {
        horizontal[row + x] =
            source[row + columns[x]] +
            source[row + x] +
            source[row + columns[x + 2]];
      }
    }
    final sums = Int32List(source.length);
    for (var y = 0; y < height; y += 1) {
      final above = rows[y] * width;
      final row = y * width;
      final below = rows[y + 2] * width;
      for (var x = 0; x < width; x += 1) {
        sums[row + x] =
            horizontal[above + x] + horizontal[row + x] + horizontal[below + x];
      }
    }
    return sums;
  }

  /// Perona-Malik anisotropic diffusion: smooths noise while preserving edges
  /// by limiting diffusion where the gradient exceeds the kappa threshold.
  Uint8List anisotropicDiffusion(
    Uint8List source, {
    required int iterations,
    required double kappa,
  }) {
    final k = kappa.clamp(5.0, 100.0);
    final k2 = k * k;
    const lambda = 0.25; // stability constant for 4-directional scheme
    final columns = _clampedIndices(width, 1);
    final rows = _clampedIndices(height, 1);

    // Work in float to avoid accumulation errors across iterations.
    var current = Float32List(source.length);
    for (var i = 0; i < source.length; i += 1) {
      current[i] = source[i].toDouble();
    }
    var next = Float32List(source.length);

    for (var iter = 0; iter < iterations.clamp(1, 15); iter += 1) {
      for (var y = 0; y < height; y += 1) {
        final above = rows[y] * width;
        final row = y * width;
        final below = rows[y + 2] * width;
        for (var x = 0; x < width; x += 1) {
          final center = current[row + x];
          final dN = current[above + x] - center;
          final dS = current[below + x] - center;
          final dW = current[row + columns[x]] - center;
          final dE = current[row + columns[x + 2]] - center;
          // Conductance: c(x) = exp(-(|∇I|/κ)²)
          next[row + x] =
              center +
              lambda *
                  (exp(-(dN * dN) / k2) * dN +
                      exp(-(dS * dS) / k2) * dS +
                      exp(-(dW * dW) / k2) * dW +
                      exp(-(dE * dE) / k2) * dE);
        }
      }
      final previous = current;
      current = next;
      next = previous;
    }

    final output = Uint8List(source.length);
    for (var i = 0; i < source.length; i += 1) {
      output[i] = _toByte(current[i]);
    }
    return output;
  }

  /// Adaptive sharpening that amplifies detail in proportion to the local
  /// edge magnitude, leaving flat regions untouched.
  List<Uint8List> edgeAwareUpscale(
    List<Uint8List> planes, {
    required double strength,
  }) {
    final s = strength.clamp(0.0, 2.0);
    // Threshold ~30/255 keeps noise from being amplified.
    const threshold = 30.0;
    final luminance = _luminance(planes);
    final columns = _clampedIndices(width, 1);
    final rows = _clampedIndices(height, 1);

    // Edge weight in [0, 1): near 1 at strong edges, 0 in flat regions.
    final weights = Float64List(luminance.length);
    for (var y = 0; y < height; y += 1) {
      final above = rows[y] * width;
      final row = y * width;
      final below = rows[y + 2] * width;
      for (var x = 0; x < width; x += 1) {
        final left = columns[x];
        final right = columns[x + 2];
        final nw = luminance[above + left];
        final ne = luminance[above + right];
        final sw = luminance[below + left];
        final se = luminance[below + right];
        final gx =
            -nw +
            ne -
            2 * luminance[row + left] +
            2 * luminance[row + right] -
            sw +
            se;
        final gy =
            -nw -
            2 * luminance[above + x] -
            ne +
            sw +
            2 * luminance[below + x] +
            se;
        final magnitude = sqrt(gx * gx + gy * gy);
        weights[row + x] = magnitude / (magnitude + threshold);
      }
    }

    return [for (final plane in planes) _amplifyDetail(plane, weights, s)];
  }

  Uint8List _amplifyDetail(Uint8List plane, Float64List weights, double s) {
    final sums = _boxSum3x3(plane);
    final output = Uint8List(plane.length);
    for (var i = 0; i < plane.length; i += 1) {
      final value = plane[i];
      output[i] = _toByte(value + (value - sums[i] / 9) * s * weights[i]);
    }
    return output;
  }

  Float64List _luminance(List<Uint8List> planes) {
    final luminance = Float64List(planes[0].length);
    if (planes.length == 1) {
      final gray = planes[0];
      for (var i = 0; i < luminance.length; i += 1) {
        luminance[i] = gray[i].toDouble();
      }
      return luminance;
    }
    final red = planes[0];
    final green = planes[1];
    final blue = planes[2];
    for (var i = 0; i < luminance.length; i += 1) {
      luminance[i] = red[i] * 0.299 + green[i] * 0.587 + blue[i] * 0.114;
    }
    return luminance;
  }
}

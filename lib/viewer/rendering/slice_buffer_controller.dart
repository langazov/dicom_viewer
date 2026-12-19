import 'package:dicom_viewer/dicom/pixel/decoded_slice.dart';
import 'package:dicom_viewer/viewer/rendering/image_filter_settings.dart';
import 'package:dicom_viewer/viewer/rendering/image_filters.dart';
import 'package:dicom_viewer/viewer/rendering/slice_display_buffer.dart';
import 'package:dicom_viewer/viewer/rendering/slice_display_mapper.dart';
import 'package:dicom_viewer/viewer/rendering/slice_render_settings.dart';
import 'package:flutter/foundation.dart';

SliceDisplayBuffer _filterInBackground(
  (SliceDisplayBuffer, SliceRenderSettings) request,
) {
  return applyImageFilter(request.$1, request.$2);
}

/// Renders one viewport's slice, and only when its inputs change.
///
/// Window/level is applied immediately. Filters on full-size images run in a
/// background isolate: the unfiltered image is shown until the result arrives,
/// and settings that were superseded while waiting are skipped.
class SliceBufferController {
  SliceBufferController({required this.onBufferReady});

  static const _mapper = SliceDisplayMapper();

  /// Below this, filtering is faster than starting an isolate.
  static const _synchronousPixelLimit = 64 * 64;

  /// Called when a background filter has replaced the displayed buffer.
  final VoidCallback onBufferReady;

  DecodedSlice? _slice;
  SliceRenderSettings? _settings;
  SliceDisplayBuffer? _base;
  SliceDisplayBuffer? _displayed;
  bool _filtering = false;
  bool _disposed = false;

  /// Returns the buffer to display now for [slice] and [settings].
  SliceDisplayBuffer bufferFor(
    DecodedSlice slice,
    SliceRenderSettings settings,
  ) {
    final previous = _settings;
    final displayed = _displayed;
    final sameSlice = identical(slice, _slice);
    if (displayed != null && sameSlice && settings == previous) {
      return displayed;
    }

    _slice = slice;
    _settings = settings;
    var base = _base;
    final baseChanged =
        base == null || !sameSlice || !settings.hasSameBaseAs(previous!);
    if (baseChanged) {
      base = _base = _mapper.mapUnfiltered(slice, settings);
    }

    if (settings.filterMode == ImageFilterMode.none) {
      return _displayed = base;
    }
    if (slice.width * slice.height <= _synchronousPixelLimit) {
      return _displayed = applyImageFilter(base, settings);
    }
    _startFilter();
    // When only filter parameters changed, the previous result is closer to
    // the final image than the unfiltered one.
    return _displayed = baseChanged || displayed == null ? base : displayed;
  }

  Future<void> _startFilter() async {
    if (_filtering) return;
    _filtering = true;
    try {
      while (!_disposed) {
        final base = _base!;
        final settings = _settings!;
        if (settings.filterMode == ImageFilterMode.none) return;
        final filtered = await compute(_filterInBackground, (base, settings));
        if (_disposed) return;
        if (identical(base, _base) && settings == _settings) {
          _displayed = filtered;
          onBufferReady();
          return;
        }
      }
    } finally {
      _filtering = false;
    }
  }

  void dispose() {
    _disposed = true;
  }
}

import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/dicom/pixel/decoded_slice.dart';
import 'package:dicom_viewer/dicom/pixel/pixel_decoder.dart';
import 'package:dicom_viewer/viewer/rendering/volume_instance_ordering.dart';

/// A stack of slices as one block of voxels, ordered x, then y, then z.
///
/// Grayscale volumes keep the original 16-bit stored values and apply the
/// rescale slope/intercept on read, which takes half the memory of floats.
class VoxelVolume {
  const VoxelVolume({
    required this.width,
    required this.height,
    required this.depth,
    required this.spacingX,
    required this.spacingY,
    required this.spacingZ,
    required this.origin,
    required this.direction,
    required this.samples,
    required this.minValue,
    required this.maxValue,
    required this.seriesInstanceUid,
    this.slope = 1,
    this.intercept = 0,
  });

  final int width;
  final int height;
  final int depth;
  final double spacingX;
  final double spacingY;
  final double spacingZ;
  final ImagePosition origin;
  final ImageOrientation direction;

  /// Raw samples: an [Int16List], [Uint16List] or [Float32List]. Use [values]
  /// or [copyRun] to read intensities.
  final List<num> samples;
  final double slope;
  final double intercept;
  final double minValue;
  final double maxValue;
  final String seriesInstanceUid;

  /// Rescaled intensities, computed on access.
  List<double> get values => _VoxelValues(this);

  double valueAt(int index) => samples[index] * slope + intercept;

  /// Copies [count] intensities, reading every [stride]-th voxel from [start]
  /// and writing every [outputStride]-th element of [output].
  void copyRun(
    Float32List output, {
    required int start,
    required int count,
    int stride = 1,
    int outputStart = 0,
    int outputStride = 1,
  }) {
    final source = samples;
    var from = start;
    var to = outputStart;
    // One loop per storage type keeps the element access monomorphic.
    if (source is Uint16List) {
      for (var i = 0; i < count; i += 1) {
        output[to] = source[from] * slope + intercept;
        from += stride;
        to += outputStride;
      }
    } else if (source is Int16List) {
      for (var i = 0; i < count; i += 1) {
        output[to] = source[from] * slope + intercept;
        from += stride;
        to += outputStride;
      }
    } else {
      for (var i = 0; i < count; i += 1) {
        output[to] = source[from] * slope + intercept;
        from += stride;
        to += outputStride;
      }
    }
  }

  double get meanValue {
    if (samples.isEmpty) return 0;
    var sum = 0.0;
    for (var i = 0; i < samples.length; i += 1) {
      sum += valueAt(i);
    }
    return sum / samples.length;
  }

  double sample(double x, double y, double z) {
    final ix = x.round().clamp(0, width - 1);
    final iy = y.round().clamp(0, height - 1);
    final iz = z.round().clamp(0, depth - 1);
    return valueAt((iz * height + iy) * width + ix);
  }
}

class _VoxelValues extends ListBase<double> {
  _VoxelValues(this._volume);

  final VoxelVolume _volume;

  @override
  int get length => _volume.samples.length;

  @override
  set length(int value) => throw UnsupportedError('Voxels are read-only.');

  @override
  double operator [](int index) => _volume.valueAt(index);

  @override
  void operator []=(int index, double value) =>
      throw UnsupportedError('Voxels are read-only.');
}

class VoxelHistogram {
  const VoxelHistogram({
    required this.bins,
    required this.minValue,
    required this.maxValue,
  });
  final List<int> bins;
  final double minValue;
  final double maxValue;
}

class VoxelVolumeBuilder {
  const VoxelVolumeBuilder({this.decoder = const PixelDecoder()});

  final PixelDecoder decoder;

  VoxelVolume build(DicomSeries series) {
    if (series.instances.isEmpty) {
      throw const VoxelVolumeException('Series has no instances.');
    }
    final sorted = VolumeInstanceOrdering.sortAndCollapseByPosition(
      series.instances,
    );
    final first = sorted.first;
    if (first.metadata.pixelData.isColor ||
        first.metadata.pixelData.isPaletteColor) {
      return _buildLuminanceVolume(sorted, decoder, series.instanceUid);
    }
    final rows = first.metadata.rows;
    final columns = first.metadata.columns;
    if (rows <= 0 || columns <= 0) {
      throw const VoxelVolumeException('Series has invalid dimensions.');
    }
    final pixelSpacing = first.metadata.pixelSpacing;
    if (pixelSpacing == null) {
      throw const VoxelVolumeException('Series is missing Pixel Spacing.');
    }
    final orientation = first.metadata.imageOrientation;
    if (orientation == null) {
      throw const VoxelVolumeException('Series is missing Image Orientation.');
    }

    final spacingX = pixelSpacing.columnMm;
    final spacingY = pixelSpacing.rowMm;
    final spacingZ = _sliceSpacing(sorted);

    final width = columns;
    final height = rows;
    final depth = sorted.length;
    final slope = first.metadata.rescaleSlope;
    final intercept = first.metadata.rescaleIntercept;
    // Some modalities (PET, for example) rescale every slice differently.
    // Those cannot share one slope, so they are stored as rescaled floats.
    final sharesRescale = sorted.every(
      (i) =>
          i.metadata.rescaleSlope == slope &&
          i.metadata.rescaleIntercept == intercept,
    );
    final sliceLength = width * height;
    final stored = sharesRescale
        ? PixelDecoder.createStoredValueList(
            first.metadata.pixelData,
            sliceLength * depth,
          )
        : null;
    final rescaled = sharesRescale ? null : Float32List(sliceLength * depth);
    var minValue = double.infinity;
    var maxValue = double.negativeInfinity;

    for (var z = 0; z < depth; z += 1) {
      final instance = sorted[z];
      final metadata = instance.metadata;
      final bytes = instance.pixelDataBytes;
      if (bytes == null) {
        throw VoxelVolumeException(
          'Instance ${instance.sopInstanceUid} has no Pixel Data.',
        );
      }
      if (metadata.columns != width || metadata.rows != height) {
        throw VoxelVolumeException(
          'Series geometry mismatch: ${metadata.columns}x${metadata.rows} vs ${width}x$height.',
        );
      }
      final double sliceMin;
      final double sliceMax;
      if (stored != null) {
        final (low, high) = decoder.decodeStoredGrayscale16(
          metadata: metadata,
          pixelBytes: bytes,
          output: stored,
          outputOffset: z * sliceLength,
        );
        (sliceMin, sliceMax) = PixelDecoder.rescaleRange(
          low,
          high,
          slope,
          intercept,
        );
      } else {
        final decoded = decoder.decodeNativeGrayscale16(
          metadata: metadata,
          pixelBytes: bytes,
        );
        rescaled!.setAll(z * sliceLength, decoded.values);
        sliceMin = decoded.minValue;
        sliceMax = decoded.maxValue;
      }
      if (sliceMin < minValue) minValue = sliceMin;
      if (sliceMax > maxValue) maxValue = sliceMax;
    }

    final origin = first.metadata.imagePosition ?? const ImagePosition(0, 0, 0);

    return VoxelVolume(
      width: width,
      height: height,
      depth: depth,
      spacingX: spacingX,
      spacingY: spacingY,
      spacingZ: spacingZ,
      origin: origin,
      direction: orientation,
      samples: stored ?? rescaled!,
      slope: sharesRescale ? slope : 1,
      intercept: sharesRescale ? intercept : 0,
      minValue: minValue.isFinite ? minValue : 0,
      maxValue: maxValue.isFinite ? maxValue : 0,
      seriesInstanceUid: series.instanceUid,
    );
  }

  VoxelVolume _buildLuminanceVolume(
    List<DicomInstance> sorted,
    PixelDecoder decoder,
    String seriesInstanceUid,
  ) {
    final first = sorted.first;
    final rows = first.metadata.rows;
    final columns = first.metadata.columns;
    if (rows <= 0 || columns <= 0) {
      throw const VoxelVolumeException('Series has invalid dimensions.');
    }
    final pixelSpacing = first.metadata.pixelSpacing;
    if (pixelSpacing == null) {
      throw const VoxelVolumeException('Series is missing Pixel Spacing.');
    }
    final orientation = first.metadata.imageOrientation;
    if (orientation == null) {
      throw const VoxelVolumeException('Series is missing Image Orientation.');
    }
    final width = columns;
    final height = rows;
    final depth = sorted.length;
    final buffer = Float32List(width * height * depth);
    var minValue = double.infinity;
    var maxValue = double.negativeInfinity;

    for (var z = 0; z < depth; z += 1) {
      final instance = sorted[z];
      final bytes = instance.pixelDataBytes;
      if (bytes == null) {
        throw VoxelVolumeException(
          'Instance ${instance.sopInstanceUid} has no Pixel Data.',
        );
      }
      final pixelData = instance.metadata.pixelData;
      final DecodedSlice decoded;
      if (pixelData.isColor) {
        decoded = decoder.decodeNativeColor(
          metadata: instance.metadata,
          pixelBytes: bytes,
        );
      } else {
        decoded = decoder.decodePaletteColor(
          metadata: instance.metadata,
          pixelBytes: bytes,
          lut: instance.paletteLut,
        );
      }
      if (decoded.width != width || decoded.height != height) {
        throw VoxelVolumeException(
          'Series geometry mismatch: ${decoded.width}x${decoded.height} vs ${width}x$height.',
        );
      }
      final channels = decoded.channels;
      final pixelCount = width * height;
      final sliceOffset = z * pixelCount;
      for (var i = 0; i < pixelCount; i += 1) {
        final double y;
        if (channels >= 3) {
          y =
              0.299 * decoded.values[i * 3] +
              0.587 * decoded.values[i * 3 + 1] +
              0.114 * decoded.values[i * 3 + 2];
        } else {
          y = decoded.values[i];
        }
        buffer[sliceOffset + i] = y;
        if (y < minValue) minValue = y;
        if (y > maxValue) maxValue = y;
      }
    }

    final origin = first.metadata.imagePosition ?? const ImagePosition(0, 0, 0);
    final spacingZ = _sliceSpacing(sorted);

    return VoxelVolume(
      width: width,
      height: height,
      depth: depth,
      spacingX: pixelSpacing.columnMm,
      spacingY: pixelSpacing.rowMm,
      spacingZ: spacingZ,
      origin: origin,
      direction: orientation,
      samples: buffer,
      minValue: minValue.isFinite ? minValue : 0,
      maxValue: maxValue.isFinite ? maxValue : 0,
      seriesInstanceUid: seriesInstanceUid,
    );
  }

  VoxelHistogram computeHistogram(VoxelVolume volume, {int bins = 64}) {
    final hist = List<int>.filled(bins, 0);
    final range = volume.maxValue - volume.minValue;
    if (range <= 0) {
      hist[0] = volume.samples.length;
      return VoxelHistogram(
        bins: hist,
        minValue: volume.minValue,
        maxValue: volume.maxValue,
      );
    }
    final scale = bins / range;
    for (var i = 0; i < volume.samples.length; i += 1) {
      final v = volume.valueAt(i);
      final b = ((v - volume.minValue) * scale).floor().clamp(0, bins - 1);
      hist[b] += 1;
    }
    return VoxelHistogram(
      bins: hist,
      minValue: volume.minValue,
      maxValue: volume.maxValue,
    );
  }

  double _sliceSpacing(List<DicomInstance> instances) {
    if (instances.length < 2) {
      return instances.first.metadata.sliceThickness ??
          instances.first.metadata.pixelSpacing?.rowMm ??
          1;
    }
    final a = instances[0].metadata.imagePosition;
    final b = instances[1].metadata.imagePosition;
    if (a != null && b != null) {
      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final dz = b.z - a.z;
      final distance = math.sqrt(dx * dx + dy * dy + dz * dz).abs();
      if (distance > 0) {
        return distance;
      }
    }
    return instances.first.metadata.sliceThickness ??
        instances.first.metadata.pixelSpacing?.rowMm ??
        1;
  }
}

class VoxelVolumeException implements Exception {
  const VoxelVolumeException(this.message);
  final String message;

  @override
  String toString() => message;
}

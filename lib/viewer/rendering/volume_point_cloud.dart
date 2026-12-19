import 'dart:math';
import 'dart:typed_data';

import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/dicom/pixel/decoded_slice.dart';
import 'package:dicom_viewer/dicom/pixel/pixel_decoder.dart';
import 'package:dicom_viewer/viewer/rendering/volume_instance_ordering.dart';
import 'package:dicom_viewer/viewer/rendering/voxel_volume.dart';
import 'package:dicom_viewer/viewer/rendering/window_level.dart';

/// Sampled voxels in flat arrays, so that a frame allocates no objects.
///
/// Points are stored in a fixed random order: any prefix is an even sample of
/// the whole volume, which is how the renderer reduces detail.
class VolumePointCloud {
  const VolumePointCloud({
    required this.positions,
    required this.intensities,
    required this.widthMm,
    required this.heightMm,
    required this.depthMm,
    required this.sliceCount,
    required this.voxelSizeMm,
  });

  /// Centered x, y, z in mm for each point.
  final Float32List positions;

  /// Windowed intensity in 0..1 for each point.
  final Float32List intensities;
  final double widthMm;
  final double heightMm;
  final double depthMm;
  final int sliceCount;

  /// Side length (mm) of each sampled voxel cube, based on pixel spacing and sampling stride.
  final double voxelSizeMm;

  int get pointCount => intensities.length;

  bool get isEmpty => intensities.isEmpty;
}

class VolumePointCloudBuilder {
  const VolumePointCloudBuilder({
    this.targetSamplesPerAxis = 36,
    this.opacityThreshold = 0.05,
  });

  final int targetSamplesPerAxis;
  final double opacityThreshold;

  /// Pass the [volume] already built from [series] to avoid decoding it again.
  VolumePointCloud build(DicomSeries series, {VoxelVolume? volume}) {
    if (series.instances.isEmpty) {
      return VolumePointCloud(
        positions: Float32List(0),
        intensities: Float32List(0),
        widthMm: 0,
        heightMm: 0,
        depthMm: 0,
        sliceCount: 0,
        voxelSizeMm: 1,
      );
    }

    final instances = VolumeInstanceOrdering.sortAndCollapseByPosition(
      series.instances,
    );

    final firstMetadata = instances.first.metadata;
    final rowSpacing = firstMetadata.pixelSpacing?.rowMm ?? 1;
    final columnSpacing = firstMetadata.pixelSpacing?.columnMm ?? 1;
    final sliceSpacing = _sliceSpacing(instances);
    final widthMm = firstMetadata.columns * columnSpacing;
    final heightMm = firstMetadata.rows * rowSpacing;
    final depthMm = max(1, instances.length - 1) * sliceSpacing;
    final repStride = max(
      1,
      max(firstMetadata.columns, firstMetadata.rows) ~/ targetSamplesPerAxis,
    );
    final voxelSizeMm = (repStride * max(columnSpacing, rowSpacing)).toDouble();
    final positions = <double>[];
    final intensities = <double>[];
    final decoder = const PixelDecoder();

    for (var sliceIndex = 0; sliceIndex < instances.length; sliceIndex += 1) {
      final instance = instances[sliceIndex];
      if (instance.pixelDataBytes == null) {
        continue;
      }

      final decoded = volume == null
          ? _decode(decoder, instance)
          : _sliceFromVolume(volume, sliceIndex, instance.metadata.pixelData);
      final windowLevel = _windowLevel(
        instance,
        decoded.minValue,
        decoded.maxValue,
      );
      final stride = max(
        1,
        max(decoded.width, decoded.height) ~/ targetSamplesPerAxis,
      );
      final z = _centered(sliceIndex * sliceSpacing, depthMm);
      final channels = decoded.channels;

      for (var y = 0; y < decoded.height; y += stride) {
        for (var x = 0; x < decoded.width; x += stride) {
          final i = y * decoded.width + x;
          final double value;
          if (channels >= 3) {
            value =
                0.299 * decoded.values[i * 3] +
                0.587 * decoded.values[i * 3 + 1] +
                0.114 * decoded.values[i * 3 + 2];
          } else {
            value = decoded.values[i];
          }
          final normalized = windowLevel.normalize(value);
          if (normalized < opacityThreshold) {
            continue;
          }

          positions
            ..add(_centered(x * columnSpacing, widthMm))
            ..add(_centered(y * rowSpacing, heightMm))
            ..add(z);
          intensities.add(normalized);
        }
      }
    }

    final (shuffledPositions, shuffledIntensities) = _shuffle(
      positions,
      intensities,
    );
    return VolumePointCloud(
      positions: shuffledPositions,
      intensities: shuffledIntensities,
      widthMm: widthMm,
      heightMm: heightMm,
      depthMm: depthMm,
      sliceCount: instances.length,
      voxelSizeMm: voxelSizeMm,
    );
  }

  DecodedSlice _decode(PixelDecoder decoder, DicomInstance instance) {
    final metadata = instance.metadata;
    final pixelBytes = instance.pixelDataBytes!;
    if (metadata.pixelData.isColor) {
      return decoder.decodeNativeColor(
        metadata: metadata,
        pixelBytes: pixelBytes,
      );
    }
    if (metadata.pixelData.isPaletteColor) {
      return decoder.decodePaletteColor(
        metadata: metadata,
        pixelBytes: pixelBytes,
        lut: instance.paletteLut,
      );
    }
    return decoder.decodeNativeGrayscale16(
      metadata: metadata,
      pixelBytes: pixelBytes,
    );
  }

  DecodedSlice _sliceFromVolume(
    VoxelVolume volume,
    int z,
    PixelDataDescriptor pixelData,
  ) {
    final length = volume.width * volume.height;
    final values = Float32List(length);
    volume.copyRun(values, start: z * length, count: length);
    // Color decodes to a fixed range; match it so both paths look the same.
    var minValue = 0.0;
    var maxValue = 255.0;
    if (!pixelData.isColor && !pixelData.isPaletteColor) {
      minValue = double.infinity;
      maxValue = double.negativeInfinity;
      for (var i = 0; i < length; i += 1) {
        final value = values[i];
        if (value < minValue) minValue = value;
        if (value > maxValue) maxValue = value;
      }
    }
    return DecodedSlice(
      width: volume.width,
      height: volume.height,
      values: values,
      minValue: minValue,
      maxValue: maxValue,
    );
  }

  (Float32List, Float32List) _shuffle(
    List<double> positions,
    List<double> intensities,
  ) {
    final count = intensities.length;
    final order = Uint32List(count);
    for (var i = 0; i < count; i += 1) {
      order[i] = i;
    }
    // Fixed seed: the same series always renders the same way.
    order.shuffle(Random(0));
    final outPositions = Float32List(count * 3);
    final outIntensities = Float32List(count);
    for (var i = 0; i < count; i += 1) {
      final from = order[i];
      outPositions[i * 3] = positions[from * 3];
      outPositions[i * 3 + 1] = positions[from * 3 + 1];
      outPositions[i * 3 + 2] = positions[from * 3 + 2];
      outIntensities[i] = intensities[from];
    }
    return (outPositions, outIntensities);
  }

  WindowLevel _windowLevel(
    DicomInstance instance,
    double minValue,
    double maxValue,
  ) {
    final center = instance.metadata.windowCenter;
    final width = instance.metadata.windowWidth;
    if (center != null && width != null && width > 0) {
      return WindowLevel(center: center, width: width);
    }

    return WindowLevel.fromRange(minValue, maxValue);
  }

  double _sliceSpacing(List<DicomInstance> instances) {
    if (instances.length < 2) {
      return instances.first.metadata.sliceThickness ??
          instances.first.metadata.pixelSpacing?.rowMm ??
          1;
    }

    final firstPosition = instances.first.metadata.imagePosition;
    final secondPosition = instances[1].metadata.imagePosition;
    if (firstPosition != null && secondPosition != null) {
      final dx = secondPosition.x - firstPosition.x;
      final dy = secondPosition.y - firstPosition.y;
      final dz = secondPosition.z - firstPosition.z;
      final distance = sqrt(dx * dx + dy * dy + dz * dz).abs();
      if (distance > 0) {
        return distance;
      }
    }

    return instances.first.metadata.sliceThickness ??
        instances.first.metadata.pixelSpacing?.rowMm ??
        1;
  }

  double _centered(double value, double extent) {
    return value - extent / 2;
  }
}

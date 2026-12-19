import 'dart:async';

import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/viewer/rendering/volume_point_cloud.dart';
import 'package:dicom_viewer/viewer/rendering/voxel_volume.dart';
import 'package:flutter/foundation.dart';

final SeriesVolumeService seriesVolumeService = SeriesVolumeService();

/// Either part can fail alone: a point cloud needs less metadata.
class _SeriesVolumes {
  const _SeriesVolumes({
    this.volume,
    this.volumeError,
    this.cloud,
    this.cloudError,
  });

  final VoxelVolume? volume;
  final Object? volumeError;
  final VolumePointCloud? cloud;
  final Object? cloudError;

  VoxelVolume get requireVolume => volume ?? (throw volumeError!);
  VolumePointCloud get requireCloud => cloud ?? (throw cloudError!);
}

_SeriesVolumes _buildVolumes(DicomSeries series) {
  VoxelVolume? volume;
  Object? volumeError;
  try {
    volume = const VoxelVolumeBuilder().build(series);
  } on Object catch (error) {
    volumeError = error;
  }
  VolumePointCloud? cloud;
  Object? cloudError;
  try {
    cloud = const VolumePointCloudBuilder().build(series, volume: volume);
  } on Object catch (error) {
    cloudError = error;
  }
  return _SeriesVolumes(
    volume: volume,
    volumeError: volumeError,
    cloud: cloud,
    cloudError: cloudError,
  );
}

/// Builds volumes in the background and shares them between viewports.
///
/// The voxel volume and its point cloud come from one job, so the series is
/// copied to an isolate and decoded only once. Only the most recent series is
/// kept, because volumes are large.
class SeriesVolumeService {
  /// Below this, starting an isolate costs more than the work itself.
  static const _synchronousPixelLimit = 256 * 1024;

  DicomSeries? _series;
  FutureOr<VoxelVolume> Function()? _volume;
  FutureOr<VolumePointCloud> Function()? _cloud;

  /// Completes synchronously when the volume is ready or cheap to build.
  FutureOr<VoxelVolume> volumeFor(DicomSeries series) {
    _ensureBuilding(series);
    return _volume!();
  }

  /// Completes synchronously when the cloud is ready or cheap to build.
  FutureOr<VolumePointCloud> pointCloudFor(DicomSeries series) {
    _ensureBuilding(series);
    return _cloud!();
  }

  void clear() {
    _series = null;
    _volume = null;
    _cloud = null;
  }

  void _ensureBuilding(DicomSeries series) {
    if (identical(_series, series)) return;
    _series = series;
    if (_pixelCount(series) <= _synchronousPixelLimit) {
      final result = _buildVolumes(series);
      _volume = () => result.requireVolume;
      _cloud = () => result.requireCloud;
      return;
    }

    final pending = compute(_buildVolumes, series).then((result) {
      // Runs before any caller resumes, so they find the finished values.
      if (identical(_series, series)) {
        if (result.volume case final ready?) _volume = () => ready;
        if (result.cloud case final ready?) _cloud = () => ready;
      }
      return result;
    });
    // Ignored only when nobody asks for that part; callers still get errors.
    final volume = pending.then((r) => r.requireVolume)..ignore();
    final cloud = pending.then((r) => r.requireCloud)..ignore();
    _volume = () => volume;
    _cloud = () => cloud;
  }

  static int _pixelCount(DicomSeries series) {
    return series.instances.fold(
      0,
      (sum, i) => sum + i.metadata.rows * i.metadata.columns,
    );
  }
}

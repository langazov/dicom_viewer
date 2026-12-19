import 'dart:typed_data';

import 'package:dicom_viewer/viewer/rendering/voxel_volume.dart';

enum MprPlane { axial, sagittal, coronal }

class MprSlice {
  const MprSlice({
    required this.plane,
    required this.normalIndex,
    required this.width,
    required this.height,
    required this.values,
    required this.spacingX,
    required this.spacingY,
  });

  final MprPlane plane;
  final int normalIndex;
  final int width;
  final int height;
  final Float32List values;
  final double spacingX;
  final double spacingY;
}

class MprSampler {
  const MprSampler();

  MprSlice sample(VoxelVolume volume, MprPlane plane, int normalIndex) {
    final n = normalIndex.clamp(0, _normalMax(volume, plane) - 1);
    final values = Float32List(
      _planeWidth(volume, plane) * _planeHeight(volume, plane),
    );
    final width = _planeWidth(volume, plane);
    final height = _planeHeight(volume, plane);
    switch (plane) {
      case MprPlane.axial:
        volume.copyRun(
          values,
          start: n * width * height,
          count: width * height,
        );
        return MprSlice(
          plane: plane,
          normalIndex: n,
          width: width,
          height: height,
          values: values,
          spacingX: volume.spacingX,
          spacingY: volume.spacingY,
        );
      case MprPlane.sagittal:
        for (var d = 0; d < width; d += 1) {
          volume.copyRun(
            values,
            start: d * height * volume.width + n,
            stride: volume.width,
            count: height,
            outputStart: d,
            outputStride: width,
          );
        }
        return MprSlice(
          plane: plane,
          normalIndex: n,
          width: width,
          height: height,
          values: values,
          spacingX: volume.spacingZ,
          spacingY: volume.spacingY,
        );
      case MprPlane.coronal:
        for (var z = 0; z < height; z += 1) {
          volume.copyRun(
            values,
            start: (z * volume.height + n) * width,
            count: width,
            outputStart: z * width,
          );
        }
        return MprSlice(
          plane: plane,
          normalIndex: n,
          width: volume.width,
          height: volume.depth,
          values: values,
          spacingX: volume.spacingX,
          spacingY: volume.spacingZ,
        );
    }
  }

  int _planeWidth(VoxelVolume volume, MprPlane plane) {
    switch (plane) {
      case MprPlane.axial:
      case MprPlane.coronal:
        return volume.width;
      case MprPlane.sagittal:
        return volume.depth;
    }
  }

  int _planeHeight(VoxelVolume volume, MprPlane plane) {
    switch (plane) {
      case MprPlane.axial:
      case MprPlane.sagittal:
        return volume.height;
      case MprPlane.coronal:
        return volume.depth;
    }
  }

  int _normalMax(VoxelVolume volume, MprPlane plane) {
    switch (plane) {
      case MprPlane.axial:
        return volume.depth;
      case MprPlane.coronal:
        return volume.height;
      case MprPlane.sagittal:
        return volume.width;
    }
  }
}

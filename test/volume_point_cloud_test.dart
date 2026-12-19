import 'dart:typed_data';

import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/viewer/rendering/volume_point_cloud.dart';
import 'package:dicom_viewer/viewer/rendering/voxel_volume.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support_series.dart';

void main() {
  test('gives the same points from a built volume as from the slices', () {
    final series = testSeries(slices: 5, size: 40);
    const builder = VolumePointCloudBuilder();
    final direct = builder.build(series);
    final reused = builder.build(
      series,
      volume: const VoxelVolumeBuilder().build(series),
    );
    expect(direct.isEmpty, isFalse);
    expect(reused.positions, direct.positions);
    expect(reused.intensities, direct.intensities);
  });

  test('builds sampled points from a DICOM series', () {
    final series = DicomSeries(
      instanceUid: 'series',
      description: 'T1',
      modality: 'MR',
      instances: [
        _instance(1, [0, 128, 255, 0], z: 0),
        _instance(2, [255, 128, 0, 255], z: 2),
      ],
    );

    final volume = const VolumePointCloudBuilder(
      targetSamplesPerAxis: 2,
      opacityThreshold: 0.01,
    ).build(series);

    expect(volume.sliceCount, 2);
    expect(volume.widthMm, 2);
    expect(volume.heightMm, 2);
    expect(volume.depthMm, 2);
    expect(volume.pointCount, 5);
    expect(volume.positions, hasLength(volume.pointCount * 3));
  });

  test('collapses repeated slice positions for multivolume series', () {
    final series = DicomSeries(
      instanceUid: 'series',
      description: 'DWI',
      modality: 'MR',
      instances: [
        _instance(1, [0, 128, 255, 0], z: 0),
        _instance(2, [255, 128, 0, 255], z: 2),
        _instance(3, [0, 128, 255, 0], z: 0),
        _instance(4, [255, 128, 0, 255], z: 2),
      ],
    );

    final volume = const VolumePointCloudBuilder(
      targetSamplesPerAxis: 2,
      opacityThreshold: 0.01,
    ).build(series);

    expect(volume.sliceCount, 2);
    expect(volume.depthMm, 2);
  });

  test('uses one compatible orientation stack from localizer series', () {
    const coronalScoutOrientation = ImageOrientation(
      rowX: 1,
      rowY: 0,
      rowZ: 0,
      columnX: 0,
      columnY: 0,
      columnZ: 1,
    );
    final series = DicomSeries(
      instanceUid: 'series',
      description: 'localizer',
      modality: 'MR',
      instances: [
        _instance(1, [0, 128, 255, 0], z: 0),
        _instance(2, [255, 128, 0, 255], z: 2),
        _instance(3, [255, 255, 255, 255], z: 4),
        _instance(4, [0, 0, 0, 0], z: 0, orientation: coronalScoutOrientation),
        _instance(5, [0, 0, 0, 0], z: 2, orientation: coronalScoutOrientation),
      ],
    );

    final volume = const VolumePointCloudBuilder(
      targetSamplesPerAxis: 2,
      opacityThreshold: 0.01,
    ).build(series);

    expect(volume.sliceCount, 3);
    expect(volume.depthMm, 4);
  });
}

DicomInstance _instance(
  int number,
  List<int> pixels, {
  required double z,
  ImageOrientation? orientation,
}) {
  return DicomInstance(
    sopClassUid: '1.2.840.10008.5.1.4.1.1.4',
    sopInstanceUid: '1.2.3.$number',
    instanceNumber: number,
    filePath: '/tmp/$number.dcm',
    metadata: DicomMetadata(
      rows: 2,
      columns: 2,
      pixelSpacing: const VoxelSpacing(rowMm: 1, columnMm: 1),
      imagePosition: ImagePosition(0, 0, z),
      imageOrientation:
          orientation ??
          const ImageOrientation(
            rowX: 1,
            rowY: 0,
            rowZ: 0,
            columnX: 0,
            columnY: 1,
            columnZ: 0,
          ),
      pixelData: const PixelDataDescriptor(
        samplesPerPixel: 1,
        bitsAllocated: 16,
        bitsStored: 8,
        highBit: 7,
        pixelRepresentation: PixelRepresentation.unsigned,
        photometricInterpretation: 'MONOCHROME2',
      ),
      transferSyntax: TransferSyntax.explicitVrLittleEndian,
    ),
    pixelDataBytes: _uint16Bytes(pixels),
  );
}

Uint8List _uint16Bytes(List<int> values) {
  final bytes = Uint8List(values.length * 2);
  final data = ByteData.sublistView(bytes);
  for (var i = 0; i < values.length; i += 1) {
    data.setUint16(i * 2, values[i], Endian.little);
  }
  return bytes;
}

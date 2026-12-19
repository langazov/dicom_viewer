import 'dart:typed_data';

import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

DicomInstance testInstance({
  required int number,
  required int rows,
  required int columns,
  required int Function(int x, int y) pixel,
  double slope = 1,
  double intercept = 0,
  bool signed = false,
}) {
  final data = ByteData(rows * columns * 2);
  for (var y = 0; y < rows; y += 1) {
    for (var x = 0; x < columns; x += 1) {
      data.setUint16(
        (y * columns + x) * 2,
        pixel(x, y) & 0xFFFF,
        Endian.little,
      );
    }
  }
  return DicomInstance(
    sopClassUid: '1.2.840.10008.5.1.4.1.1.4',
    sopInstanceUid: '1.2.3.4.$number',
    instanceNumber: number,
    filePath: '/tmp/$number.dcm',
    metadata: DicomMetadata(
      rows: rows,
      columns: columns,
      pixelSpacing: const VoxelSpacing(rowMm: 1, columnMm: 1),
      imagePosition: ImagePosition(0, 0, number.toDouble()),
      imageOrientation: const ImageOrientation(
        rowX: 1,
        rowY: 0,
        rowZ: 0,
        columnX: 0,
        columnY: 1,
        columnZ: 0,
      ),
      pixelData: PixelDataDescriptor(
        samplesPerPixel: 1,
        bitsAllocated: 16,
        bitsStored: 16,
        highBit: 15,
        pixelRepresentation: signed
            ? PixelRepresentation.signed
            : PixelRepresentation.unsigned,
        photometricInterpretation: 'MONOCHROME2',
      ),
      transferSyntax: TransferSyntax.explicitVrLittleEndian,
      rescaleSlope: slope,
      rescaleIntercept: intercept,
    ),
    pixelDataBytes: data.buffer.asUint8List(),
  );
}

DicomSeries testSeries({
  int slices = 4,
  int size = 16,
  String uid = '1.2.3.4',
}) {
  return DicomSeries(
    instanceUid: uid,
    description: 'T1',
    modality: 'MR',
    instances: [
      for (var z = 0; z < slices; z += 1)
        testInstance(
          number: z + 1,
          rows: size,
          columns: size,
          pixel: (x, y) => (x * 31 + y * 17 + z * 101) % 1000,
        ),
    ],
  );
}

DicomImportResult testImport(DicomSeries series) {
  return DicomImportResult(
    patients: [
      DicomPatient(
        id: 'P1',
        displayName: 'Test^Patient',
        studies: [
          DicomStudy(
            instanceUid: '1.2.3',
            description: 'Brain',
            studyDate: DateTime(2026, 6, 9),
            series: [series],
          ),
        ],
      ),
    ],
    skippedFiles: const [],
  );
}

/// Like `pumpAndSettle`, but also lets real image decoding finish. Until it
/// does, viewports show a spinner that would keep `pumpAndSettle` waiting.
Future<void> settleWithImages(WidgetTester tester) async {
  // Closes menus and drawers, and lets a fake import complete.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  for (var i = 0; i < 250; i += 1) {
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  await tester.pumpAndSettle();
}

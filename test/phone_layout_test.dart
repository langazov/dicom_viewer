import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/dicom/import/dicom_import_adapter.dart';
import 'package:dicom_viewer/dicom/import/dicom_import_runner.dart';
import 'package:dicom_viewer/dicom/import/dicom_import_source.dart';
import 'package:dicom_viewer/viewer/widgets/mpr_view.dart';
import 'package:dicom_viewer/viewer/widgets/viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support_series.dart';

class _Adapter implements DicomImportAdapter {
  @override
  Future<DicomImportAdapterResult?> pickFiles() async =>
      const DicomImportAdapterResult(
        sources: [DicomImportSource(filePath: '/tmp/slice.dcm')],
      );

  @override
  Future<DicomImportAdapterResult?> pickDirectory() => pickFiles();
}

class _Runner extends DicomImportRunner {
  @override
  Future<DicomImportResult> importSources(
    List<DicomImportSource> sources,
  ) async {
    final second = testSeries(slices: 6, uid: '1.2.3.5');
    return DicomImportResult(
      skippedFiles: const [],
      patients: [
        DicomPatient(
          id: 'P1',
          displayName: 'Test^Patient',
          studies: [
            DicomStudy(
              instanceUid: '1.2.3',
              description: 'Brain',
              studyDate: null,
              series: [
                testSeries(),
                DicomSeries(
                  instanceUid: second.instanceUid,
                  description: 'T2',
                  modality: 'MR',
                  instances: second.instances,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

void main() {
  testWidgets('portrait phone opens the first series and can switch', (
    tester,
  ) async {
    // iPhone 15 Pro in portrait.
    // Set on the view, not the surface: the layout reads MediaQuery.
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ViewerScreen(importAdapter: _Adapter(), importRunner: _Runner()),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Import DICOM data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import files'));
    await settleWithImages(tester);

    String uid() => tester
        .widget<MprView>(find.byType(MprView).first)
        .volume
        .seriesInstanceUid;
    expect(uid(), '1.2.3.4');

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('T2'));
    await settleWithImages(tester);
    expect(find.text('T2'), findsNothing, reason: 'the drawer closes');
    expect(uid(), '1.2.3.5');
  });
}

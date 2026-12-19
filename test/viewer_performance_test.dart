import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/dicom/import/dicom_import_adapter.dart';
import 'package:dicom_viewer/dicom/import/dicom_import_runner.dart';
import 'package:dicom_viewer/dicom/import/dicom_import_source.dart';
import 'package:dicom_viewer/viewer/widgets/metadata_panel.dart';
import 'package:dicom_viewer/viewer/widgets/mpr_view.dart';
import 'package:dicom_viewer/viewer/widgets/slice_image_view.dart';
import 'package:dicom_viewer/viewer/widgets/viewer_screen.dart';
import 'package:flutter/gestures.dart';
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
  const _Runner(this.series);

  final DicomSeries series;

  @override
  Future<DicomImportResult> importSources(
    List<DicomImportSource> sources,
  ) async => testImport(series);
}

// Axial, sagittal and coronal, in layout order.
Finder _view(int index) => find.byType(SliceImageView).at(index);

SliceImageView _widget(WidgetTester tester, int index) =>
    tester.widget<SliceImageView>(_view(index));

Future<void> _settleImages(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
}

Future<void> _open(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1280, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: ViewerScreen(
        importAdapter: _Adapter(),
        importRunner: _Runner(testSeries()),
      ),
    ),
  );
  await tester.tap(find.byTooltip('Import DICOM data'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Import files'));
  await settleWithImages(tester);
  await tester.tap(find.text('T1'));
  await tester.pump();
  await _settleImages(tester);
}

void main() {
  testWidgets('zooming re-renders no pixels and rebuilds only its viewport', (
    tester,
  ) async {
    await _open(tester);
    final before = [for (var i = 0; i < 3; i += 1) _widget(tester, i)];
    final metadata = tester.widget(find.byType(MetadataPanel));

    before[0].onZoomChanged!(2);
    await tester.pump();

    expect(_widget(tester, 0).zoom, 2);
    for (var i = 0; i < 3; i += 1) {
      expect(_widget(tester, i).buffer, same(before[i].buffer));
    }
    expect(_widget(tester, 1), same(before[1]));
    expect(_widget(tester, 2), same(before[2]));
    expect(tester.widget(find.byType(MetadataPanel)), same(metadata));
  });

  testWidgets('sagittal and coronal share one volume', (tester) async {
    await _open(tester);
    final views = tester.widgetList<MprView>(find.byType(MprView)).toList();
    expect(views, hasLength(2));
    expect(views[0].volume, same(views[1].volume));
  });

  testWidgets('scrolling an MPR viewport moves by one slice', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Coronal'));
    await tester.pumpAndSettle();
    expect(find.text('Coronal 8'), findsOneWidget);

    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(_view(2)),
        scrollDelta: const Offset(0, 60),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coronal 9'), findsOneWidget);
  });

  testWidgets('measurements survive zoom and filters but not a slice change', (
    tester,
  ) async {
    await _open(tester);
    // Measurements are painted; the view's state is private.
    int measurements() {
      final dynamic state = tester.state(_view(0));
      final overlay = tester
          .widgetList<CustomPaint>(
            find.descendant(of: _view(0), matching: find.byType(CustomPaint)),
          )
          .map((w) => w.painter)
          .firstWhere((p) => '${p.runtimeType}' == '_ToolOverlayPainter');
      expect(state, isNotNull);
      return ((overlay as dynamic).distances as List).length;
    }

    await tester.tap(find.byIcon(Icons.straighten).first);
    await tester.pumpAndSettle();
    final center = tester.getCenter(_view(0));
    await tester.tapAt(center - const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(center + const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(measurements(), 1);

    final buffer = _widget(tester, 0).buffer;
    _widget(tester, 0).onZoomChanged!(2);
    await tester.pump();
    expect(measurements(), 1);
    _widget(tester, 0).onInvertToggled!();
    await tester.pump();
    expect(_widget(tester, 0).buffer, isNot(same(buffer)));
    expect(measurements(), 1);

    await tester.tap(find.byTooltip('Next slice'));
    await tester.pump();
    expect(measurements(), 0);
  });
}

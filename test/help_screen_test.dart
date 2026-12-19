import 'package:dicom_viewer/viewer/state/viewer_state.dart';
import 'package:dicom_viewer/viewer/widgets/help_screen.dart';
import 'package:dicom_viewer/viewer/widgets/viewer_toolbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget toolbarApp({required bool compact}) => MaterialApp(
    home: Scaffold(
      appBar: ViewerToolbar(
        state: const ViewerState(),
        onImportFiles: () {},
        onImportDirectory: () {},
        onLayoutChanged: (_) {},
        onToolChanged: (_) {},
        compact: compact,
      ),
    ),
  );

  testWidgets('help button opens the help screen and back returns', (
    tester,
  ) async {
    await tester.pumpWidget(toolbarApp(compact: false));
    await tester.tap(find.byTooltip('Help'));
    await tester.pumpAndSettle();

    expect(find.byType(HelpScreen), findsOneWidget);
    expect(find.text('Open images'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(HelpScreen), findsNothing);
  });

  testWidgets('compact toolbar with help fits a phone width', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(toolbarApp(compact: true));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Help'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Your data'), 400);
    expect(tester.takeException(), isNull);
  });
}

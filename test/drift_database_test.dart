import 'package:dicom_viewer/storage/drift_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support_series.dart';

void main() {
  late DicomDatabase database;

  setUp(() => database = DicomDatabase(NativeDatabase.memory()));
  tearDown(() => database.close());

  test('saves and reloads an import without copying pixel data', () async {
    final repository = DriftStudyRepository(database);
    await repository.saveImport(testImport(testSeries()));
    await repository.saveImport(testImport(testSeries()));

    expect((await repository.listPatients()).single.studyCount, 1);
    expect(
      (await repository.listStudiesForPatient('P1')).single.seriesCount,
      1,
    );
    expect(
      (await repository.listSeriesForStudy('1.2.3')).single.instanceCount,
      4,
    );

    final loaded = (await repository.loadImportForPatient('P1'))!;
    expect(loaded.studies.single.seriesCount, 1);
    expect(loaded.series.single.instanceCount, 4);
    expect(loaded.instances.map((i) => i.filePath), [
      for (var i = 1; i <= 4; i += 1) '/tmp/$i.dcm',
    ]);
    expect(loaded.instances.every((i) => i.pixelData == null), isTrue);
  });

  test('stores pixel data when paths cannot be reopened', () async {
    final repository = DriftStudyRepository(database, storePixelData: true);
    await repository.saveImport(testImport(testSeries()));
    final loaded = (await repository.loadImportForPatient('P1'))!;
    expect(loaded.instances.first.pixelData, hasLength(16 * 16 * 2));
  });

  test('finds a series\' instances through an index', () async {
    final plan = await database
        .customSelect(
          'EXPLAIN QUERY PLAN SELECT * FROM instances '
          "WHERE series_instance_uid = 'x'",
        )
        .get();
    expect(plan.single.read<String>('detail'), contains('instances_series'));
  });

  test('upgrading from version 1 adds the indexes', () async {
    final old = DicomDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw
            ..execute('CREATE TABLE studies (patient_id TEXT)')
            ..execute('CREATE TABLE series_table (study_instance_uid TEXT)')
            ..execute(
              'CREATE TABLE instances '
              '(series_instance_uid TEXT, study_instance_uid TEXT)',
            )
            ..execute('CREATE TABLE annotations (series_instance_uid TEXT)')
            ..execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(old.close);
    final indexes = await old
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' ORDER BY name",
        )
        .get();
    expect(indexes.map((r) => r.read<String>('name')), [
      'annotations_series',
      'instances_series',
      'instances_study',
      'series_study',
      'studies_patient',
    ]);
  });
}

import 'dart:async';
import 'dart:typed_data';

import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/dicom/pixel/decoded_slice.dart';
import 'package:dicom_viewer/viewer/rendering/image_filter_settings.dart';
import 'package:dicom_viewer/viewer/rendering/image_filters.dart';
import 'package:dicom_viewer/viewer/rendering/series_volume_service.dart';
import 'package:dicom_viewer/viewer/rendering/slice_buffer_controller.dart';
import 'package:dicom_viewer/viewer/rendering/slice_display_buffer.dart';
import 'package:dicom_viewer/viewer/rendering/slice_display_mapper.dart';
import 'package:dicom_viewer/viewer/rendering/slice_render_settings.dart';
import 'package:dicom_viewer/viewer/rendering/voxel_volume.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support_series.dart';

DecodedSlice _slice(int size) {
  return DecodedSlice(
    width: size,
    height: size,
    values: Float32List.fromList([
      for (var i = 0; i < size * size; i += 1) ((i * 37) % 256).toDouble(),
    ]),
    minValue: 0,
    maxValue: 255,
  );
}

SliceRenderSettings _settings(ImageFilterMode mode, {double width = 255}) =>
    SliceRenderSettings(
      windowCenter: 127.5,
      windowWidth: width,
      filterMode: mode,
    );

void main() {
  for (final mode in ImageFilterMode.values) {
    test('${mode.name}: gray fast path matches the color path', () {
      final settings = _settings(mode);
      final gray = const SliceDisplayMapper().mapUnfiltered(
        _slice(24),
        settings,
      );
      expect(gray.isGray, isTrue);
      final color = SliceDisplayBuffer(
        width: gray.width,
        height: gray.height,
        rgba: gray.rgba,
      );
      final a = applyImageFilter(gray, settings).rgba;
      final b = applyImageFilter(color, settings).rgba;
      for (var i = 0; i < a.length; i += 1) {
        expect((a[i] - b[i]).abs(), lessThanOrEqualTo(1), reason: 'byte $i');
      }
    });
  }

  test('controller reuses the buffer until something relevant changes', () {
    final controller = SliceBufferController(onBufferReady: () {});
    final slice = _slice(8);
    final first = controller.bufferFor(slice, _settings(ImageFilterMode.none));
    expect(
      controller.bufferFor(slice, _settings(ImageFilterMode.none)),
      same(first),
    );
    expect(
      controller.bufferFor(slice, _settings(ImageFilterMode.none, width: 100)),
      isNot(same(first)),
    );
  });

  test('large images show unfiltered, then only the latest filter', () async {
    final ready = Completer<void>();
    var notifications = 0;
    final controller = SliceBufferController(
      onBufferReady: () {
        notifications += 1;
        ready.complete();
      },
    );
    final slice = _slice(128);
    const mapper = SliceDisplayMapper();
    final stale = _settings(ImageFilterMode.sharpen, width: 50);
    final latest = _settings(ImageFilterMode.sharpen, width: 200);

    controller.bufferFor(slice, stale);
    final preview = controller.bufferFor(slice, latest);
    expect(preview.rgba, mapper.mapUnfiltered(slice, latest).rgba);

    await ready.future;
    expect(notifications, 1);
    expect(
      controller.bufferFor(slice, latest).rgba,
      applyImageFilter(preview, latest).rgba,
    );
  });

  test('volume service builds large volumes once, in the background', () async {
    final service = SeriesVolumeService();
    final series = testSeries(slices: 8, size: 256);
    final first = service.volumeFor(series);
    expect(first, isA<Future<VoxelVolume>>());
    expect(service.volumeFor(series), same(first));
    final volume = await first;
    expect(volume.depth, 8);
    expect(service.volumeFor(series), same(volume));
  });

  test('volume service reports build errors to every caller', () async {
    final service = SeriesVolumeService();
    final good = testSeries(slices: 8, size: 256);
    final broken = DicomSeries(
      instanceUid: 'broken',
      description: '',
      modality: 'MR',
      instances: [
        for (final i in good.instances)
          DicomInstance(
            sopClassUid: i.sopClassUid,
            sopInstanceUid: i.sopInstanceUid,
            instanceNumber: i.instanceNumber,
            filePath: i.filePath,
            metadata: i.metadata,
          ),
      ],
    );
    await expectLater(
      service.volumeFor(broken),
      throwsA(isA<VoxelVolumeException>()),
    );
    await expectLater(
      service.volumeFor(broken),
      throwsA(isA<VoxelVolumeException>()),
    );
  });

  group('VoxelVolume storage', () {
    VoxelVolume build(List<double> slopes, {bool signed = false}) {
      return const VoxelVolumeBuilder().build(
        DicomSeries(
          instanceUid: 's',
          description: '',
          modality: 'CT',
          instances: [
            for (var z = 0; z < slopes.length; z += 1)
              testInstance(
                number: z,
                rows: 2,
                columns: 2,
                signed: signed,
                slope: slopes[z],
                intercept: -1024,
                pixel: (x, y) => x + y * 2 + (signed ? -2 : 65000),
              ),
          ],
        ),
      );
    }

    test('keeps 16-bit samples and rescales on read', () {
      final volume = build([1, 1]);
      expect(volume.samples, isA<Uint16List>());
      expect(volume.values, [for (var i = 0; i < 8; i++) 63976.0 + i % 4]);
      expect((volume.minValue, volume.maxValue), (63976, 63979));
    });

    test('supports signed samples and negative slopes', () {
      final volume = build([-2, -2], signed: true);
      expect(volume.samples, isA<Int16List>());
      expect(volume.values.take(4), [-1020, -1022, -1024, -1026]);
      expect((volume.minValue, volume.maxValue), (-1026, -1020));
    });

    test('falls back to floats when slices rescale differently', () {
      final volume = build([1, 0.5]);
      expect(volume.samples, isA<Float32List>());
      expect(volume.values.first, 63976);
      expect(volume.values[4], 31476);
    });
  });
}

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dicom_viewer/viewer/rendering/point_cloud_projector.dart';
import 'package:dicom_viewer/viewer/rendering/volume_point_cloud.dart';
import 'package:dicom_viewer/viewer/widgets/volume_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support_series.dart';

VolumePointCloud _cloud(List<double> positions, List<double> intensities) {
  return VolumePointCloud(
    positions: Float32List.fromList(positions),
    intensities: Float32List.fromList(intensities),
    widthMm: 10,
    heightMm: 10,
    depthMm: 10,
    sliceCount: 2,
    voxelSizeMm: 1,
  );
}

int _project(
  PointCloudProjector projector,
  VolumePointCloud cloud, {
  double threshold = 0,
  PointCloudBounds? bounds,
  int? maxPoints,
}) {
  return projector.project(
    cloud,
    rotationX: 0,
    rotationY: 0,
    scale: 1,
    centerX: 50,
    centerY: 50,
    viewWidth: 100,
    viewHeight: 100,
    squareSize: 2,
    threshold: threshold,
    bounds: bounds,
    maxPoints: maxPoints,
  );
}

void main() {
  test('orders squares back to front', () {
    final projector = PointCloudProjector();
    final count = _project(
      projector,
      _cloud([1, 0, 4, 2, 0, -4, 3, 0, 0], [1, 1, 1]),
    );
    expect(count, 3);
    expect(
      [for (var i = 0; i < 3; i += 1) projector.quadPositions[i * 8]],
      [51, 52, 50],
    );
  });

  test('applies threshold, bounds, view culling and the point limit', () {
    final projector = PointCloudProjector();
    final cloud = _cloud([0, 0, 0, 4, 0, 0, 900, 0, 0], [0.2, 0.8, 1]);
    expect(_project(projector, cloud), 2);
    expect(_project(projector, cloud, threshold: 0.5), 1);
    expect(_project(projector, cloud, maxPoints: 1), 1);
    // Hidden points do not use up the limit.
    expect(_project(projector, cloud, threshold: 0.5, maxPoints: 1), 1);
    expect(
      _project(
        projector,
        cloud,
        bounds: const PointCloudBounds(
          minX: -1,
          maxX: 1,
          minY: -1,
          maxY: 1,
          minZ: -1,
          maxZ: 1,
        ),
      ),
      1,
    );
  });

  testWidgets('volume view paints gray voxels', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 300,
              height: 300,
              child: Material(
                color: Colors.black,
                child: VolumeView(series: testSeries(slices: 40, size: 40)),
              ),
            ),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final pixels = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!.buffer.asUint8List();
    });
    // The volume covers the center of the view and has no color of its own.
    var lit = 0;
    for (var y = 130; y < 170; y += 1) {
      for (var x = 130; x < 170; x += 1) {
        final o = (y * 300 + x) * 4;
        if (pixels![o] > 40 &&
            pixels[o] == pixels[o + 1] &&
            pixels[o] == pixels[o + 2]) {
          lit += 1;
        }
      }
    }
    expect(lit, greaterThan(1400));
  });
}

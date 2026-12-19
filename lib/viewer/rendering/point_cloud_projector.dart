import 'dart:math';
import 'dart:typed_data';

import 'package:dicom_viewer/viewer/rendering/volume_point_cloud.dart';

/// Axis-aligned bounds in the point cloud's centered mm coordinates.
class PointCloudBounds {
  const PointCloudBounds({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.minZ,
    required this.maxZ,
  });

  final double minX, maxX, minY, maxY, minZ, maxZ;
}

/// Rotates a point cloud and lays it out as back-to-front colored squares.
///
/// Buffers are reused between frames, so results are only valid until the
/// next call to [project].
class PointCloudProjector {
  /// Squares per batch: the most that 16-bit vertex indices can address.
  static const quadsPerBatch = 16384;

  static const _depthBuckets = 8192;

  Float32List _x = Float32List(0);
  Float32List _y = Float32List(0);
  Uint16List _bucket = Uint16List(0);
  Uint8List _level = Uint8List(0);
  Uint32List _order = Uint32List(0);
  final Uint32List _bucketStart = Uint32List(_depthBuckets + 1);

  /// Four x, y corners for each square, back to front.
  Float32List quadPositions = Float32List(0);

  /// Four ARGB colors for each square, back to front.
  Int32List quadColors = Int32List(0);

  /// Triangle indices shared by every batch.
  static final Uint16List quadIndices = _buildQuadIndices();

  static final Int32List _colors = _buildColors();

  /// Fills [quadPositions] and [quadColors]; returns the number of squares.
  ///
  /// [maxPoints] limits the visible squares. Points are in random order, so
  /// the first ones found are an even sample of what is on screen.
  int project(
    VolumePointCloud cloud, {
    required double rotationX,
    required double rotationY,
    required double scale,
    required double centerX,
    required double centerY,
    required double viewWidth,
    required double viewHeight,
    required double squareSize,
    required double threshold,
    PointCloudBounds? bounds,
    int? maxPoints,
  }) {
    final total = cloud.pointCount;
    final limit = min(total, maxPoints ?? total);
    _ensureCapacity(limit);

    final positions = cloud.positions;
    final intensities = cloud.intensities;
    final xs = _x, ys = _y, buckets = _bucket, levels = _level;
    final half = squareSize / 2;
    final cosX = cos(rotationX), sinX = sin(rotationX);
    final cosY = cos(rotationY), sinY = sin(rotationY);

    // No point is further from the center than half the box diagonal.
    final radius =
        sqrt(
              cloud.widthMm * cloud.widthMm +
                  cloud.heightMm * cloud.heightMm +
                  cloud.depthMm * cloud.depthMm,
            ) /
            2 +
        1e-6;
    final bucketScale = (_depthBuckets - 1) / (radius * 2);
    final bucketStart = _bucketStart..fillRange(0, _depthBuckets + 1, 0);

    var count = 0;
    for (var i = 0; i < total && count < limit; i += 1) {
      final intensity = intensities[i];
      if (intensity < threshold) continue;
      final x = positions[i * 3];
      final y = positions[i * 3 + 1];
      final z = positions[i * 3 + 2];
      if (bounds != null &&
          (x < bounds.minX ||
              x > bounds.maxX ||
              y < bounds.minY ||
              y > bounds.maxY ||
              z < bounds.minZ ||
              z > bounds.maxZ)) {
        continue;
      }
      final z1 = z * cosY - x * sinY;
      final px = centerX + (x * cosY + z * sinY) * scale;
      final py = centerY + (y * cosX - z1 * sinX) * scale;
      if (px + half < 0 ||
          px - half > viewWidth ||
          py + half < 0 ||
          py - half > viewHeight) {
        continue;
      }
      final depth = y * sinX + z1 * cosX;
      final bucket = ((depth + radius) * bucketScale).toInt().clamp(
        0,
        _depthBuckets - 1,
      );
      xs[count] = px;
      ys[count] = py;
      levels[count] = (intensity * 255 + 0.5).toInt().clamp(0, 255);
      buckets[count] = bucket;
      bucketStart[bucket + 1] += 1;
      count += 1;
    }

    // Counting sort by depth: linear, unlike comparing every pair of points.
    for (var b = 0; b < _depthBuckets; b += 1) {
      bucketStart[b + 1] += bucketStart[b];
    }
    final order = _order;
    for (var i = 0; i < count; i += 1) {
      order[bucketStart[buckets[i]]++] = i;
    }

    final quads = quadPositions, colors = quadColors, palette = _colors;
    for (var i = 0; i < count; i += 1) {
      final from = order[i];
      final left = xs[from] - half, right = xs[from] + half;
      final top = ys[from] - half, bottom = ys[from] + half;
      final p = i * 8;
      quads[p] = left;
      quads[p + 1] = top;
      quads[p + 2] = right;
      quads[p + 3] = top;
      quads[p + 4] = right;
      quads[p + 5] = bottom;
      quads[p + 6] = left;
      quads[p + 7] = bottom;
      final color = palette[levels[from]];
      final c = i * 4;
      colors[c] = color;
      colors[c + 1] = color;
      colors[c + 2] = color;
      colors[c + 3] = color;
    }
    return count;
  }

  void _ensureCapacity(int count) {
    if (_x.length >= count) return;
    _x = Float32List(count);
    _y = Float32List(count);
    _bucket = Uint16List(count);
    _level = Uint8List(count);
    _order = Uint32List(count);
    quadPositions = Float32List(count * 8);
    quadColors = Int32List(count * 4);
  }

  static Int32List _buildColors() {
    final colors = Int32List(256);
    for (var gray = 0; gray < 256; gray += 1) {
      final alpha = (40 + gray / 255 * 180).round();
      colors[gray] = alpha << 24 | gray << 16 | gray << 8 | gray;
    }
    return colors;
  }

  static Uint16List _buildQuadIndices() {
    final indices = Uint16List(quadsPerBatch * 6);
    for (var i = 0; i < quadsPerBatch; i += 1) {
      final v = i * 4;
      final o = i * 6;
      indices[o] = v;
      indices[o + 1] = v + 1;
      indices[o + 2] = v + 2;
      indices[o + 3] = v;
      indices[o + 4] = v + 2;
      indices[o + 5] = v + 3;
    }
    return indices;
  }
}

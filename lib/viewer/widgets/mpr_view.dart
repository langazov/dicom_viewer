import 'package:dicom_viewer/dicom/pixel/decoded_slice.dart';
import 'package:dicom_viewer/viewer/rendering/mpr_sampler.dart';
import 'package:dicom_viewer/viewer/rendering/image_filter_settings.dart';
import 'package:dicom_viewer/viewer/rendering/slice_buffer_controller.dart';
import 'package:dicom_viewer/viewer/rendering/slice_render_settings.dart';
import 'package:dicom_viewer/viewer/rendering/voxel_volume.dart';
import 'package:dicom_viewer/viewer/widgets/slice_image_view.dart';
import 'package:flutter/material.dart';

class MprView extends StatefulWidget {
  const MprView({
    super.key,
    required this.volume,
    required this.plane,
    required this.normalIndex,
    this.windowCenter = 0,
    this.windowWidth = 1,
    this.invert = false,
    this.contrast = 1,
    this.brightness = 0,
    this.smoothing = false,
    this.filterMode = ImageFilterMode.none,
    this.bilateralRadius = 2,
    this.bilateralSigma = 0.12,
    this.sharpenAmount = 0.35,
    this.anisotropicIterations = 5,
    this.anisotropicKappa = 25.0,
    this.edgeUpscaleStrength = 1.0,
    this.onSliceScrolled,
    this.zoom = 1,
    this.panX = 0,
    this.panY = 0,
    this.fitMode = true,
    this.tool = SliceImageTool.none,
    this.onSliceIndexChanged,
    this.onZoomChanged,
    this.onPanChanged,
    this.onResetRequested,
    this.onFitRequested,
  });

  final VoxelVolume volume;
  final MprPlane plane;
  final int normalIndex;
  final double windowCenter;
  final double windowWidth;
  final bool invert;
  final double contrast;
  final double brightness;
  final bool smoothing;
  final ImageFilterMode filterMode;
  final int bilateralRadius;
  final double bilateralSigma;
  final double sharpenAmount;
  final int anisotropicIterations;
  final double anisotropicKappa;
  final double edgeUpscaleStrength;

  /// Called with the number of slices to move: positive is forward.
  final ValueChanged<int>? onSliceScrolled;
  final double zoom;
  final double panX;
  final double panY;
  final bool fitMode;
  final SliceImageTool tool;
  final ValueChanged<int>? onSliceIndexChanged;
  final ValueChanged<double>? onZoomChanged;
  final ValueChanged<Offset>? onPanChanged;
  final VoidCallback? onResetRequested;
  final VoidCallback? onFitRequested;

  @override
  State<MprView> createState() => _MprViewState();
}

class _MprViewState extends State<MprView> {
  static const _sampler = MprSampler();

  late int _normalIndex;
  late MprSlice _slice;
  late DecodedSlice _decoded;
  late final _controller = SliceBufferController(
    onBufferReady: () => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _sampleSlice();
  }

  @override
  void didUpdateWidget(covariant MprView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.volume, widget.volume) ||
        oldWidget.plane != widget.plane ||
        oldWidget.normalIndex != widget.normalIndex) {
      _sampleSlice();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _sampleSlice() {
    final volume = widget.volume;
    _normalIndex = widget.normalIndex.clamp(
      0,
      _maxNormal(volume, widget.plane) - 1,
    );
    _slice = _sampler.sample(volume, widget.plane, _normalIndex);
    _decoded = DecodedSlice(
      width: _slice.width,
      height: _slice.height,
      values: _slice.values,
      minValue: volume.minValue,
      maxValue: volume.maxValue,
    );
  }

  @override
  Widget build(BuildContext context) {
    final slice = _slice;
    final buffer = _controller.bufferFor(
      _decoded,
      SliceRenderSettings(
        windowCenter: widget.windowCenter,
        windowWidth: widget.windowWidth,
        invert: widget.invert,
        contrast: widget.contrast,
        brightness: widget.brightness,
        filterMode: widget.filterMode,
        bilateralRadius: widget.bilateralRadius,
        bilateralSigma: widget.bilateralSigma,
        sharpenAmount: widget.sharpenAmount,
        anisotropicIterations: widget.anisotropicIterations,
        anisotropicKappa: widget.anisotropicKappa,
        edgeUpscaleStrength: widget.edgeUpscaleStrength,
      ),
    );
    return SliceImageView(
      buffer: buffer,
      sliceId: _decoded,
      pixelAspectRatio: slice.spacingY == 0
          ? 1
          : slice.spacingX / slice.spacingY,
      orientationCorners: _orientationCorners(widget.plane),
      windowCenter: widget.windowCenter,
      windowWidth: widget.windowWidth,
      zoom: widget.zoom,
      panX: widget.panX,
      panY: widget.panY,
      smoothing: widget.smoothing,
      fitMode: widget.fitMode,
      tool: widget.tool,
      measurementUnitMm: slice.spacingY,
      onZoomChanged: widget.onZoomChanged,
      onPanChanged: widget.onPanChanged,
      onResetRequested: widget.onResetRequested,
      onFitRequested: widget.onFitRequested,
      onSliceScrolled: widget.onSliceScrolled,
      sliceLabel: '${_planeLabel(widget.plane)} ${_normalIndex + 1}',
      scaleBarMm:
          slice.spacingX *
          (widget.plane == MprPlane.axial
              ? widget.volume.width
              : widget.plane == MprPlane.sagittal
              ? widget.volume.depth
              : widget.volume.width),
    );
  }

  static int _maxNormal(VoxelVolume v, MprPlane plane) {
    switch (plane) {
      case MprPlane.axial:
        return v.depth;
      case MprPlane.coronal:
        return v.height;
      case MprPlane.sagittal:
        return v.width;
    }
  }

  static String _planeLabel(MprPlane plane) {
    return switch (plane) {
      MprPlane.axial => 'Axial',
      MprPlane.sagittal => 'Sagittal',
      MprPlane.coronal => 'Coronal',
    };
  }

  static ViewOrientationCorners _orientationCorners(MprPlane plane) {
    return switch (plane) {
      MprPlane.sagittal => ViewOrientationCorners.sagittal,
      MprPlane.coronal => ViewOrientationCorners.coronal,
      MprPlane.axial => ViewOrientationCorners.axial,
    };
  }
}

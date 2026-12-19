import 'package:dicom_viewer/viewer/rendering/image_filter_settings.dart';

/// Everything besides the pixel values that affects how a slice looks.
///
/// Has value equality so that viewports can skip re-rendering when nothing
/// relevant changed (for example while panning or zooming).
class SliceRenderSettings {
  const SliceRenderSettings({
    required this.windowCenter,
    required this.windowWidth,
    this.invert = false,
    this.contrast = 1,
    this.brightness = 0,
    this.filterMode = ImageFilterMode.none,
    this.bilateralRadius = 2,
    this.bilateralSigma = 0.12,
    this.sharpenAmount = 0.35,
    this.anisotropicIterations = 5,
    this.anisotropicKappa = 25.0,
    this.edgeUpscaleStrength = 1.0,
  });

  final double windowCenter;
  final double windowWidth;
  final bool invert;
  final double contrast;
  final double brightness;
  final ImageFilterMode filterMode;
  final int bilateralRadius;
  final double bilateralSigma;
  final double sharpenAmount;
  final int anisotropicIterations;
  final double anisotropicKappa;
  final double edgeUpscaleStrength;

  /// Whether the unfiltered image would be identical for [other].
  bool hasSameBaseAs(SliceRenderSettings other) {
    return other.windowCenter == windowCenter &&
        other.windowWidth == windowWidth &&
        other.invert == invert &&
        other.contrast == contrast &&
        other.brightness == brightness;
  }

  @override
  bool operator ==(Object other) {
    return other is SliceRenderSettings &&
        hasSameBaseAs(other) &&
        other.filterMode == filterMode &&
        other.bilateralRadius == bilateralRadius &&
        other.bilateralSigma == bilateralSigma &&
        other.sharpenAmount == sharpenAmount &&
        other.anisotropicIterations == anisotropicIterations &&
        other.anisotropicKappa == anisotropicKappa &&
        other.edgeUpscaleStrength == edgeUpscaleStrength;
  }

  @override
  int get hashCode => Object.hash(
    windowCenter,
    windowWidth,
    invert,
    contrast,
    brightness,
    filterMode,
    bilateralRadius,
    bilateralSigma,
    sharpenAmount,
    anisotropicIterations,
    anisotropicKappa,
    edgeUpscaleStrength,
  );
}

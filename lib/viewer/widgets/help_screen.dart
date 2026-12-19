import 'package:flutter/material.dart';

/// In-app help: how to open studies and use the viewer.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: const [
                _HelpSection(
                  icon: Icons.file_open,
                  title: 'Open images',
                  items: [
                    _HelpItem(
                      'Import files',
                      'Use the Import button in the top bar and choose '
                          '"Import files" to pick one or more DICOM files.',
                    ),
                    _HelpItem(
                      'Import folder',
                      'Choose "Import folder" to load every DICOM file in a '
                          'folder. Files that are not DICOM are skipped and '
                          'counted in the status bar.',
                    ),
                    _HelpItem(
                      'Cancel',
                      'While an import is running, the Cancel button stops it.',
                    ),
                    _HelpItem(
                      'First series opens automatically',
                      'After an import, the first series is shown right away.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.folder_open,
                  title: 'Choose a series',
                  items: [
                    _HelpItem(
                      'Series list',
                      'Series are grouped by patient and study. Tap a series '
                          'to open it. On a phone, open the list with the menu '
                          'button at the top left.',
                    ),
                    _HelpItem(
                      'Search',
                      'Type in the search field to filter the list.',
                    ),
                    _HelpItem(
                      'Hide patient name',
                      'The eye button replaces patient names with their IDs.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.grid_view,
                  title: 'Views',
                  items: [
                    _HelpItem(
                      'Single or 2x2',
                      'The layout switch in the top bar shows one view, or '
                          'four at once: Axial, Sagittal, Coronal and 3D.',
                    ),
                    _HelpItem(
                      'Active view',
                      'Tap a view to make it active. Tools, zoom and slice '
                          'scrolling apply to the active view.',
                    ),
                    _HelpItem(
                      'Sagittal, Coronal and 3D',
                      'These are built from the whole series, so they need a '
                          'series with at least two slices.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.swipe_vertical,
                  title: 'Move through slices',
                  items: [
                    _HelpItem(
                      'Slider and arrows',
                      'Use the slider or the arrow buttons at the bottom. The '
                          'Axial / Sag / Cor switch next to it picks which '
                          'view the slider controls.',
                    ),
                    _HelpItem(
                      'Swipe',
                      'While the image is fitted to the view, drag up or down '
                          'on it to change slice.',
                    ),
                    _HelpItem(
                      'Mouse wheel or trackpad',
                      'Scroll over a slice view to change slice.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.zoom_in,
                  title: 'Zoom and pan',
                  items: [
                    _HelpItem(
                      'Zoom',
                      'Pinch with two fingers on a slice view.',
                    ),
                    _HelpItem(
                      'Pan',
                      'Once zoomed in, drag with one finger or the mouse to '
                          'move the image.',
                    ),
                    _HelpItem(
                      'Fit or reset',
                      'Double-tap a slice view to switch between the fitted '
                          'image and the reset view.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.tune,
                  title: 'Tools',
                  items: [
                    _HelpItem(
                      'Where to find them',
                      'Pick a tool in the Tools tab or from the tool menu in '
                          'the top bar.',
                    ),
                    _HelpItem(
                      'Pan and Zoom',
                      'The standard mode: swipe through slices, pinch to '
                          'zoom, drag to pan.',
                    ),
                    _HelpItem(
                      'W/L (window/level)',
                      'Drag left or right to change the window width '
                          '(contrast), and up or down to change the level '
                          '(brightness). The current values are shown in the '
                          'view.',
                    ),
                    _HelpItem(
                      'Distance',
                      'Tap two points to measure the distance between them.',
                    ),
                    _HelpItem(
                      'Angle',
                      'Tap three points. The angle is measured at the second '
                          'point.',
                    ),
                    _HelpItem(
                      'Crosshair',
                      'Tap or drag to place a crosshair on the image.',
                    ),
                    _HelpItem(
                      'Measurements are per slice',
                      'Distances, angles and the crosshair are cleared when '
                          'you move to another slice. They are not saved.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.contrast,
                  title: 'Image settings',
                  items: [
                    _HelpItem(
                      'Contrast and Lightness',
                      'Sliders in the Image tab adjust how the picture is '
                          'displayed.',
                    ),
                    _HelpItem(
                      'Smoothing',
                      'Softens pixel edges when the image is zoomed in.',
                    ),
                    _HelpItem(
                      'Filter',
                      'Optional filters: Bilateral (reduces noise, keeps '
                          'edges), Sharpen, Bilateral + sharpen, Anisotropic '
                          'diffusion and Edge-aware upscale. Each filter '
                          'shows its own sliders.',
                    ),
                    _HelpItem(
                      'Reset',
                      'The Reset button in the Image tab restores the default '
                          'image settings.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.view_in_ar,
                  title: '3D view',
                  items: [
                    _HelpItem('Rotate', 'Drag to rotate the volume.'),
                    _HelpItem(
                      'Zoom',
                      'Pinch, or scroll with the mouse wheel or trackpad.',
                    ),
                    _HelpItem(
                      'Reset',
                      'Double-tap to return to the starting angle and zoom.',
                    ),
                    _HelpItem(
                      'Threshold',
                      'The Threshold slider hides darker parts of the volume '
                          'so brighter structures stand out.',
                    ),
                    _HelpItem(
                      'Points or boxes',
                      'The cube button switches how the volume is drawn.',
                    ),
                    _HelpItem(
                      'Clip box',
                      'The crop button shows three range sliders that cut the '
                          'volume along each axis. "Reset" restores the full '
                          'volume.',
                    ),
                  ],
                ),
                _HelpSection(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Your data',
                  items: [
                    _HelpItem(
                      'Local only',
                      'Images are read and displayed on this device. The app '
                          'does not upload them.',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HelpItem {
  const _HelpItem(this.title, this.body);

  final String title;
  final String body;
}

class _HelpSection extends StatelessWidget {
  const _HelpSection({
    required this.icon,
    required this.title,
    required this.items,
  });

  final IconData icon;
  final String title;
  final List<_HelpItem> items;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: const Color(0xFF20272C),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          initiallyExpanded: true,
          shape: const Border(),
          leading: Icon(icon, color: const Color(0xFF39A9A7)),
          title: Text(title, style: text.titleMedium),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.body,
                      style: text.bodyMedium?.copyWith(
                        color: const Color(0xFFB8C7CD),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

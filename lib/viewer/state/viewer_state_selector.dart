import 'package:dicom_viewer/viewer/state/viewer_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Rebuilds only when the value returned by [select] changes.
///
/// [builder] receives the whole state, so [select] must cover every field the
/// subtree reads, including inside its callbacks. Records are convenient: they
/// compare field by field.
class ViewerStateSelector extends StatefulWidget {
  const ViewerStateSelector({
    super.key,
    required this.state,
    required this.select,
    required this.builder,
  });

  final ValueListenable<ViewerState> state;
  final Object? Function(ViewerState state) select;
  final Widget Function(BuildContext context, ViewerState state) builder;

  @override
  State<ViewerStateSelector> createState() => _ViewerStateSelectorState();
}

class _ViewerStateSelectorState extends State<ViewerStateSelector> {
  Object? _selected;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_handleChange);
  }

  @override
  void didUpdateWidget(covariant ViewerStateSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      oldWidget.state.removeListener(_handleChange);
      widget.state.addListener(_handleChange);
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_handleChange);
    super.dispose();
  }

  void _handleChange() {
    if (widget.select(widget.state.value) != _selected) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state.value;
    _selected = widget.select(state);
    return widget.builder(context, state);
  }
}

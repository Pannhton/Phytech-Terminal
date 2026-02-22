import 'package:flutter/material.dart';

class SplitPane extends StatefulWidget {
  final Axis axis;
  final Widget first;
  final Widget second;
  final double initialRatio;
  final double dividerSize;
  final Color dividerColor;

  const SplitPane({
    super.key,
    required this.axis,
    required this.first,
    required this.second,
    this.initialRatio = 0.5,
    this.dividerSize = 6,
    required this.dividerColor,
  });

  @override
  State<SplitPane> createState() => _SplitPaneState();
}

class _SplitPaneState extends State<SplitPane> {
  late double _ratio;

  @override
  void initState() {
    super.initState();
    _ratio = widget.initialRatio.clamp(0.15, 0.85);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final total = widget.axis == Axis.horizontal
            ? constraints.maxWidth
            : constraints.maxHeight;
        final divider = widget.dividerSize;
        final available = (total - divider).clamp(0.0, total);
        final firstSize = available * _ratio;
        final secondSize = available - firstSize;

        final dividerWidget = MouseRegion(
          cursor: widget.axis == Axis.horizontal
              ? SystemMouseCursors.resizeLeftRight
              : SystemMouseCursors.resizeUpDown,
          child: Container(
            width: widget.axis == Axis.horizontal ? divider : double.infinity,
            height: widget.axis == Axis.vertical ? divider : double.infinity,
            color: widget.dividerColor,
          ),
        );

        return Flex(
          direction: widget.axis,
          children: [
            SizedBox(
              width: widget.axis == Axis.horizontal ? firstSize : null,
              height: widget.axis == Axis.vertical ? firstSize : null,
              child: widget.first,
            ),
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanUpdate: (details) {
                final delta = widget.axis == Axis.horizontal
                    ? details.delta.dx
                    : details.delta.dy;
                if (available <= 0) return;
                setState(() {
                  _ratio = ((_ratio * available) + delta) / available;
                  _ratio = _ratio.clamp(0.15, 0.85);
                });
              },
              child: dividerWidget,
            ),
            SizedBox(
              width: widget.axis == Axis.horizontal ? secondSize : null,
              height: widget.axis == Axis.vertical ? secondSize : null,
              child: widget.second,
            ),
          ],
        );
      },
    );
  }
}

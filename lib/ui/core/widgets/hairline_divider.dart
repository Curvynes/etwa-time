import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Subtle 1px horizontal or vertical hairline separator inside grouped lists and cards.
class HairlineDivider extends StatelessWidget {
  const HairlineDivider({
    super.key,
    this.vertical = false,
    this.indent = 0,
    this.endIndent = 0,
    this.color,
  });

  final bool vertical;
  final double indent;
  final double endIndent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final lineColor = color ?? c.hairline;

    if (vertical) {
      return Container(
        width: BbcBorder.hairline,
        margin: EdgeInsets.only(top: indent, bottom: endIndent),
        color: lineColor,
      );
    }

    return Container(
      height: BbcBorder.hairline,
      margin: EdgeInsets.only(left: indent, right: endIndent),
      color: lineColor,
    );
  }
}

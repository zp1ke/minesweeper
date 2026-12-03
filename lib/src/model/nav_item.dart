import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// One destination in the bottom navigation bar.
class NavItem {
  /// Creates a destination.
  NavItem({
    required this.titleBuilder,
    required this.body,
    required this.icon,
    this.key,
    this.actions,
  });

  /// Optional key used to find this destination.
  final Key? key;

  /// Builds the title shown in the app bar and navigation bar. Resolved at
  /// build time so a locale switch updates the labels.
  final String Function(BuildContext context) titleBuilder;

  /// Page built for this destination.
  final Widget body;

  /// Navigation icon.
  final FaIconData icon;

  /// App-bar actions shown while this destination is selected.
  final List<Widget>? actions;
}

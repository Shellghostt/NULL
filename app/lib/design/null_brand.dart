import 'package:flutter/widgets.dart';

/// Decorative brand mark; neighbouring NULL text supplies the accessible name.
class NullBrandIcon extends StatelessWidget {
  const NullBrandIcon({super.key, this.size = 28});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/branding/null-app-icon.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.high,
    excludeFromSemantics: true,
  );
}

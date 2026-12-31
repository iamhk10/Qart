import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Dish thumbnail with a letter fallback when there is no photo or it cannot load.
class DishPhoto extends StatelessWidget {
  const DishPhoto({super.key, required this.url, required this.name, this.bytes, this.size = 56});

  final String url;
  final String name;
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: context.colors.surfaceContainerHighest,
      child: Center(child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase())),
    );
    final picked = bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: SizedBox.square(
        dimension: size,
        child: picked != null
            ? Image.memory(picked, fit: BoxFit.cover)
            : url.isEmpty
                ? fallback
                : Image.network(url,
                    fit: BoxFit.cover, cacheWidth: (size * 3).round(), errorBuilder: (_, _, _) => fallback),
      ),
    );
  }
}

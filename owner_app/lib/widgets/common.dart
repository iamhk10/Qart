import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../utils/actions.dart';

class Loading extends StatelessWidget {
  const Loading({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message = '', this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppTheme.gap,
          children: [
            Icon(icon, size: 48, color: context.colors.outline),
            Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
            if (message.isNotEmpty) Text(message, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState(this.error, {super.key});

  final Object error;

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load',
        message: errorText(error),
      );
}

/// A small coloured label, used for diet type and status.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Text(label, style: context.text.labelSmall?.copyWith(color: tint)),
    );
  }
}

class DietPill extends StatelessWidget {
  const DietPill(this.dietType, {super.key});

  final String dietType;

  @override
  Widget build(BuildContext context) => Pill(
        switch (dietType) { 'non_veg' => 'Non-Veg', 'egg' => 'Egg', _ => 'Veg' },
        color: context.statusColors.diet(dietType),
      );
}

class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.value, {super.key, this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold ? context.text.titleMedium?.copyWith(fontWeight: FontWeight.bold) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

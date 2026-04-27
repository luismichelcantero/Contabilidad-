import 'package:contabilidad/theme.dart';
import 'package:flutter/material.dart';

/// Tile reutilizable para listas de candidatos de vinculación.
///
/// - Soporta badge (ej: "YA VINCULADO")
/// - Permite deshabilitar selección manteniendo el candidato visible
class LinkCandidateTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final List<String> subtitles;
  final String? badgeText;
  final bool enabled;
  final bool selected;
  final VoidCallback? onTap;

  const LinkCandidateTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitles,
    this.badgeText,
    this.enabled = true,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: iconColor),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(title, style: context.textStyles.titleSmall?.semiBold)),
                          if (badgeText != null) ...[
                            const SizedBox(width: 8),
                            _Badge(text: badgeText!),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final s in subtitles) ...[
                        Text(s, style: context.textStyles.bodySmall?.withColor(theme.colorScheme.onSurfaceVariant)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle : Icons.chevron_right,
                  color: selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;

  const _Badge({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(text, style: context.textStyles.labelSmall?.semiBold),
    );
  }
}

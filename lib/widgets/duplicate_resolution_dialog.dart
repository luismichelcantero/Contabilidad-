import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/link_candidate_tile.dart';
import 'package:flutter/material.dart';

sealed class DupResolution<T> {
  final T? selected;
  const DupResolution._(this.selected);
  const factory DupResolution.linkExisting(T selected) = DupResolutionLinkExisting<T>;
  const factory DupResolution.createAnyway({List<String> ignoredCandidateIds}) = DupResolutionCreateAnyway<T>;
  const factory DupResolution.cancel() = DupResolutionCancel<T>;
}

final class DupResolutionLinkExisting<T> extends DupResolution<T> {
  const DupResolutionLinkExisting(T selected) : super._(selected);
}

final class DupResolutionCreateAnyway<T> extends DupResolution<T> {
  final List<String> ignoredCandidateIds;
  const DupResolutionCreateAnyway({this.ignoredCandidateIds = const []}) : super._(null);
}

final class DupResolutionCancel<T> extends DupResolution<T> {
  const DupResolutionCancel() : super._(null);
}

/// Diálogo para resolver duplicados con 3 opciones fijas:
/// - Vincular existente (requiere seleccionar un candidato)
/// - Crear nuevo de todas formas
/// - Cancelar
///
/// El botón "Vincular existente" se deshabilita hasta que se seleccione un candidato.
class DuplicateResolutionDialog<T> extends StatefulWidget {
  final String title;
  final String hint;
  final List<T> candidates;
  final String Function(T candidate) candidateId;
  final bool Function(T candidate) isCandidateLinked;

  final IconData icon;
  final Color iconColor;

  final String Function(T candidate) titleBuilder;
  final List<String> Function(T candidate) subtitleBuilder;

  /// Called only when the user chose "Vincular existente".
  /// If this throws, the dialog will stay open.
  final Future<void> Function(T selected) onLinkExisting;

  const DuplicateResolutionDialog({
    super.key,
    required this.title,
    required this.hint,
    required this.candidates,
    required this.candidateId,
    required this.isCandidateLinked,
    required this.icon,
    required this.iconColor,
    required this.titleBuilder,
    required this.subtitleBuilder,
    required this.onLinkExisting,
  });

  @override
  State<DuplicateResolutionDialog<T>> createState() => _DuplicateResolutionDialogState<T>();
}

class _DuplicateResolutionDialogState<T> extends State<DuplicateResolutionDialog<T>> {
  T? _selected;
  bool _isLinking = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canLink = _selected != null && !widget.isCandidateLinked(_selected as T) && !_isLinking;

    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.candidates.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final c = widget.candidates[index];
                  final linked = widget.isCandidateLinked(c);
                  return LinkCandidateTile(
                    icon: widget.icon,
                    iconColor: widget.iconColor,
                    title: widget.titleBuilder(c),
                    subtitles: widget.subtitleBuilder(c),
                    badgeText: linked ? 'YA VINCULADO' : null,
                    enabled: !linked,
                    selected: identical(_selected, c),
                    onTap: () => setState(() => _selected = c),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            if (!canLink)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(widget.hint, style: context.textStyles.bodySmall?.withColor(theme.colorScheme.onSurfaceVariant)),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: canLink
              ? () async {
                  final selected = _selected as T;
                  setState(() => _isLinking = true);
                  try {
                    await widget.onLinkExisting(selected);
                    if (!context.mounted) return;
                    Navigator.pop(context, DupResolution.linkExisting(selected));
                  } catch (_) {
                    if (!context.mounted) return;
                    setState(() => _isLinking = false);
                  }
                }
              : null,
          child: _isLinking ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Vincular existente'),
        ),
        TextButton(
          onPressed: () {
            final ignoredIds = widget.candidates.map(widget.candidateId).toList(growable: false);
            Navigator.pop(context, DupResolution.createAnyway(ignoredCandidateIds: ignoredIds));
          },
          child: const Text('Crear nuevo de todas formas'),
        ),
        TextButton(onPressed: () => Navigator.pop(context, const DupResolution.cancel()), child: const Text('Cancelar')),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';

String renderFormatKind(AppLocalizations l10n, RenderFormat format) {
  if (format.imageSequence) return l10n.renderFormatImageSequence;
  if (format.video && format.audio) return l10n.renderFormatVideoAudio;
  if (format.video) return l10n.renderFormatVideo;
  return l10n.renderFormatAudio;
}

int availableRenderFormats(List<RenderFormat> formats) =>
    formats.where((f) => f.available).length;

class RenderFormatsDialog extends StatelessWidget {
  final String title;
  final List<RenderFormat> formats;
  final String error;

  const RenderFormatsDialog({
    super.key,
    required this.title,
    required this.formats,
    this.error = '',
  });

  Widget _section(
    BuildContext context,
    String heading,
    List<RenderFormat> items,
    bool available,
  ) {
    if (items.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          for (final format in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    available ? Icons.check_circle_outline : Icons.block,
                    size: 18,
                    color: available ? cs.primary : cs.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      format.label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${format.extension} · ${renderFormatKind(context.l10n, format)}',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final available = [
      for (final f in formats)
        if (f.available) f,
    ];
    final unavailable = [
      for (final f in formats)
        if (!f.available) f,
    ];
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 560,
        child: error.isNotEmpty
            ? Text(l10n.renderFormatsProbeError(error))
            : formats.isEmpty
                ? Text(l10n.renderFormatsUnknown)
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.renderFormatsAvailableCount(
                            available.length,
                            formats.length,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _section(
                            context, l10n.availableFormats, available, true),
                        _section(
                          context,
                          l10n.unavailableFormats,
                          unavailable,
                          false,
                        ),
                      ],
                    ),
                  ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

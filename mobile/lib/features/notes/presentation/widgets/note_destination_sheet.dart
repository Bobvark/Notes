import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/context_extensions.dart';
import '../../../../core/theme/tokens/anchor_tokens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/note.dart';
import '../notes_controller.dart';

typedef NoteDestination = ({bool isNew, Note? existingNote});

/// Prompts the user to save as a new note or attach to an existing editable note.
Future<NoteDestination?> showNoteDestinationPicker(
  BuildContext context,
  WidgetRef ref, {
  String title = 'Save to',
}) {
  return showModalBottomSheet<NoteDestination>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _NoteDestinationSheet(title: title),
  );
}

class _NoteDestinationSheet extends ConsumerStatefulWidget {
  const _NoteDestinationSheet({required this.title});

  final String title;

  @override
  ConsumerState<_NoteDestinationSheet> createState() =>
      _NoteDestinationSheetState();
}

class _NoteDestinationSheetState extends ConsumerState<_NoteDestinationSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.anchor;
    final notes = (ref.watch(allActiveNotesProvider).value ?? const <Note>[])
        .where((n) => n.canEdit && !n.isTrashed)
        .toList();
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? notes
        : [
            for (final n in notes)
              if (n.title.toLowerCase().contains(q)) n,
          ];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              widget.title,
              style: AppTypography.sheetTitle.copyWith(color: colors.appText),
            ),
            AppButton(
              label: 'Save as new note',
              icon: LucideIcons.plus,
              onPressed: () =>
                  Navigator.of(context).pop((isNew: true, existingNote: null)),
            ),
            if (notes.isNotEmpty) ...[
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Or search existing notes…',
                  prefixIcon: const Icon(LucideIcons.search, size: 16),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AnchorTokens.radiusTile),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final note = filtered[i];
                    final label = note.title.trim().isEmpty
                        ? context.l10n.noteUntitled
                        : note.title;
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        LucideIcons.stickyNote,
                        size: 18,
                        color: colors.appMuted,
                      ),
                      title: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(
                        context,
                      ).pop((isNew: false, existingNote: note)),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

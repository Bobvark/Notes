import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/preferences_repository.dart';
import '../../../l10n/app_localizations.dart';
import 'note_actions.dart';

enum NoteFolder {
  notes,
  tagless,
  archive,
  trash;

  String titleIn(AppLocalizations l10n) => switch (this) {
    NoteFolder.notes => l10n.navNotes,
    NoteFolder.tagless => 'Tagless notes',
    NoteFolder.archive => l10n.navArchive,
    NoteFolder.trash => l10n.navTrash,
  };

  String searchHintIn(AppLocalizations l10n) => switch (this) {
    NoteFolder.notes => l10n.searchNotes,
    NoteFolder.tagless => 'Search tagless notes',
    NoteFolder.archive => l10n.searchArchive,
    NoteFolder.trash => l10n.searchTrash,
  };

  List<NoteAction> get selectionActions => switch (this) {
    NoteFolder.notes || NoteFolder.tagless => const [
      NoteAction.tag,
      NoteAction.pin,
      NoteAction.archive,
      NoteAction.trash,
    ],
    NoteFolder.archive => const [NoteAction.unarchive, NoteAction.trash],
    NoteFolder.trash => const [NoteAction.restore, NoteAction.deleteForever],
  };
}

class NoteFolderNotifier extends Notifier<NoteFolder> {
  bool _loadedDefault = false;

  @override
  NoteFolder build() {
    if (!_loadedDefault) {
      _loadedDefault = true;
      Future<void>(() async {
        final saved = await ref
            .read(preferencesRepositoryProvider)
            .getDefaultNoteFolder();
        if (saved == 'tagless' && state == NoteFolder.notes) {
          state = NoteFolder.tagless;
        }
      });
    }
    return NoteFolder.notes;
  }

  void go(NoteFolder folder) => state = folder;
}

final noteFolderProvider = NotifierProvider<NoteFolderNotifier, NoteFolder>(
  NoteFolderNotifier.new,
);

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/display_density.dart';
import '../../tags/domain/tag.dart';

typedef ShareNoteTarget = ({String id, String title});

/// Saved as `context.json`; keep `ShareFolder.swift` in step.
class ShareContext {
  const ShareContext({
    this.userId,
    this.themeMode = ThemeMode.system,
    this.density = DisplayDensity.standard,
    this.tags = const [],
    this.notes = const [],
  });

  static const version = 1;

  /// Null while signed out.
  final String? userId;
  final ThemeMode themeMode;
  final DisplayDensity density;

  /// In name order.
  final List<Tag> tags;

  /// Editable notes in recent order.
  final List<ShareNoteTarget> notes;

  Map<String, Object?> toJson() => {
    'version': version,
    'userId': userId,
    'theme': themeMode.name,
    'density': density.name,
    'tags': [
      for (final tag in tags)
        {'id': tag.id, 'name': tag.name, 'color': tag.color},
    ],
    'notes': [
      for (final note in notes) {'id': note.id, 'title': note.title},
    ],
  };

  static ShareContext fromJson(Object? json) {
    if (json is! Map<String, Object?>) return const ShareContext();
    final userId = json['userId'];
    final tags = json['tags'];
    final notes = json['notes'];
    return ShareContext(
      userId: userId is String && userId.isNotEmpty ? userId : null,
      themeMode:
          ThemeMode.values.asNameMap()[json['theme']] ?? ThemeMode.system,
      density:
          DisplayDensity.values.asNameMap()[json['density']] ??
          DisplayDensity.standard,
      tags: [
        if (tags is List)
          for (final tag in tags)
            if (tag case {'id': final String id, 'name': final String name})
              Tag(
                id: id,
                name: name,
                color: switch (tag['color']) {
                  final String color => color,
                  _ => null,
                },
              ),
      ],
      notes: [
        if (notes is List)
          for (final note in notes)
            if (note case {'id': final String id, 'title': final String title})
              (id: id, title: title),
      ],
    );
  }
}

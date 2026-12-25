import 'package:freezed_annotation/freezed_annotation.dart';

part 'note_attachment.freezed.dart';
part 'note_attachment.g.dart';

enum AttachmentType {
  image,
  audio,
  file;

  static AttachmentType fromString(String value) {
    return AttachmentType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AttachmentType.file,
    );
  }

  static AttachmentType fromMimeType(String mimeType) {
    if (mimeType.startsWith('image/')) return AttachmentType.image;
    if (mimeType.startsWith('audio/')) return AttachmentType.audio;
    return AttachmentType.file;
  }
}

const recordingFilePrefix = 'recording_';

enum AttachmentKind {
  picture,
  voiceNote,
  audioFile,
  document;

  static AttachmentKind of({
    required String mimeType,
    required String filename,
  }) => switch (AttachmentType.fromMimeType(mimeType)) {
    AttachmentType.image => AttachmentKind.picture,
    AttachmentType.audio when filename.startsWith(recordingFilePrefix) =>
      AttachmentKind.voiceNote,
    AttachmentType.audio => AttachmentKind.audioFile,
    AttachmentType.file => AttachmentKind.document,
  };
}

/// Must match the server's limit.
const maxAttachmentBytes = 50 * 1024 * 1024;

class AttachmentTooBigException implements Exception {
  const AttachmentTooBigException();
}

enum AttachmentSyncStatus {
  synced('synced'),
  pendingUpload('pending_upload'),
  pendingCopy('pending_copy'),
  uploadFailed('upload_failed'),
  pendingDelete('pending_delete');

  const AttachmentSyncStatus(this.dbValue);
  final String dbValue;

  static AttachmentSyncStatus fromString(String value) {
    return AttachmentSyncStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => AttachmentSyncStatus.synced,
    );
  }
}

@freezed
abstract class NoteAttachment with _$NoteAttachment {
  const NoteAttachment._();

  const factory NoteAttachment({
    required String id,
    required String noteId,
    required AttachmentType type,
    required String originalFilename,
    required String mimeType,
    required int fileSize,
    @Default(0) int position,
    String? uploadedByUserId,
    @JsonKey(includeFromJson: false, includeToJson: false) String? localPath,
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(false)
    bool isPendingUpload,
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(false)
    bool isUploadFailed,

    /// Set until the server has made this copy; its file is the original's.
    @JsonKey(includeFromJson: false, includeToJson: false) String? copiedFromId,
    @JsonKey(includeFromJson: false, includeToJson: false)
    String? copiedFromNoteId,
    String? createdAt,
  }) = _NoteAttachment;

  factory NoteAttachment.fromJson(Map<String, dynamic> json) =>
      _$NoteAttachmentFromJson(json);

  bool get isImage => type == AttachmentType.image;
  bool get isAudio => type == AttachmentType.audio;
  bool get isFile => type == AttachmentType.file;
  bool get isPdf =>
      mimeType == 'application/pdf' ||
      originalFilename.toLowerCase().endsWith('.pdf');

  AttachmentKind get kind =>
      AttachmentKind.of(mimeType: mimeType, filename: originalFilename);
}

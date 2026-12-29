import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/motion/haptics.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/context_extensions.dart';
import '../../../../core/theme/tokens/anchor_tokens.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/pressable.dart';
import '../../data/repository/attachment_file_provider.dart';
import '../../data/repository/note_attachments_repository.dart';
import '../../domain/note_attachment.dart';
import 'attachment_tile.dart';
import 'note_surface.dart';

class FileCard extends ConsumerStatefulWidget {
  const FileCard({
    super.key,
    required this.attachment,
    required this.appearance,
    this.onOpenPdf,
    this.onDelete,
  });

  final NoteAttachment attachment;
  final NoteAppearance appearance;
  final Future<void> Function(String localPath)? onOpenPdf;
  final VoidCallback? onDelete;

  @override
  ConsumerState<FileCard> createState() => _FileCardState();
}

class _FileCardState extends ConsumerState<FileCard> {
  bool _opening = false;

  IconData _iconFor(NoteAttachment attachment) {
    final lower = attachment.originalFilename.toLowerCase();
    if (attachment.isPdf) return LucideIcons.fileText;
    if (lower.endsWith('.xlsx') ||
        lower.endsWith('.xls') ||
        lower.endsWith('.csv') ||
        lower.endsWith('.ods')) {
      return LucideIcons.fileSpreadsheet;
    }
    if (lower.endsWith('.doc') ||
        lower.endsWith('.docx') ||
        lower.endsWith('.txt') ||
        lower.endsWith('.md')) {
      return LucideIcons.fileText;
    }
    return LucideIcons.file;
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _open() async {
    if (_opening) return;
    Haptics.light();
    if (widget.attachment.isUploadFailed) {
      await ref.read(noteAttachmentsRepositoryProvider).retryFailedUploads();
      if (mounted) {
        AppSnackbar.show(context, 'Retrying upload…', kind: SnackbarKind.info);
      }
      return;
    }
    setState(() => _opening = true);
    try {
      final path = await ref.read(
        attachmentFileProvider(attachmentFileKeyOf(widget.attachment)).future,
      );
      if (!mounted) return;
      if (path == null) {
        AppSnackbar.show(
          context,
          'File is not available offline yet',
          kind: SnackbarKind.error,
        );
        return;
      }
      if (widget.attachment.isPdf && widget.onOpenPdf != null) {
        await widget.onOpenPdf!(path);
        return;
      }
      final result = await OpenFilex.open(path);
      if (result.type != ResultType.done && mounted) {
        await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
      }
    } catch (_) {
      if (mounted) {
        AppSnackbar.show(
          context,
          'Could not open ${widget.attachment.originalFilename}',
          kind: SnackbarKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.anchor;
    final radius = BorderRadius.circular(AnchorTokens.radiusTile);
    final name = widget.attachment.originalFilename;

    return AttachmentTile(
      width: 210,
      appearance: widget.appearance,
      deleteLabel: 'Remove $name',
      onDelete: widget.onDelete,
      child: Pressable(
        style: PressStyle.button,
        onTap: _open,
        semanticLabel: name,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: widget.appearance.colors.surface,
            borderRadius: radius,
            border: Border.all(color: colors.appText.withValues(alpha: 0.08)),
          ),
          child: Row(
            spacing: 10,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.accentStrong.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _opening
                    ? Padding(
                        padding: const EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.accentStrong,
                        ),
                      )
                    : Icon(
                        _iconFor(widget.attachment),
                        size: 20,
                        color: colors.accentStrong,
                      ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.footnote.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.appText,
                      ),
                    ),
                    Text(
                      widget.attachment.isUploadFailed
                          ? 'Upload failed • Tap to retry'
                          : widget.attachment.isPendingUpload
                          ? '${_formatSize(widget.attachment.fileSize)} • Pending sync'
                          : widget.attachment.isPdf
                          ? 'PDF • ${_formatSize(widget.attachment.fileSize)} • Tap to view/markup'
                          : _formatSize(widget.attachment.fileSize),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.footnote.copyWith(
                        color: widget.attachment.isUploadFailed
                            ? const Color(0xFFD32F2F)
                            : widget.appearance.colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

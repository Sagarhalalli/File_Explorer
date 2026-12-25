import 'package:flutter/material.dart';

import '../../../../../domain/models/fs_entry.dart';
import '../../../../core/utils/formatters.dart';
import '../../view_models/file_explorer_view_model.dart';

/// Right-hand details and live preview inspector pane.
class InspectorPanel extends StatelessWidget {
  const InspectorPanel({
    super.key,
    required this.viewModel,
    required this.onDuplicate,
    required this.onRename,
    required this.onMove,
    required this.onDelete,
    required this.onClose,
  });

  final FileExplorerViewModel viewModel;
  final ValueChanged<FsEntry> onDuplicate;
  final ValueChanged<FsEntry> onRename;
  final ValueChanged<FsEntry> onMove;
  final ValueChanged<FsEntry> onDelete;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final entry = viewModel.inspectedEntry;
    final isDark = scheme.brightness == Brightness.dark;

    return Container(
      width: 310,
      color: isDark
          ? scheme.surfaceContainerLowest
          : scheme.surfaceContainerLow.withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
            child: Row(
              children: [
                Text(
                  'Details & Preview',
                  style: textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close inspector',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: entry == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.preview_outlined,
                            size: 40,
                            color: scheme.outline,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Select a file or folder to inspect its metadata and preview.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _InspectorBody(
                    viewModel: viewModel,
                    entry: entry,
                    onDuplicate: () => onDuplicate(entry),
                    onRename: () => onRename(entry),
                    onMove: () => onMove(entry),
                    onDelete: () => onDelete(entry),
                  ),
          ),
        ],
      ),
    );
  }
}

class _InspectorBody extends StatelessWidget {
  const _InspectorBody({
    required this.viewModel,
    required this.entry,
    required this.onDuplicate,
    required this.onRename,
    required this.onMove,
    required this.onDelete,
  });

  final FileExplorerViewModel viewModel;
  final FsEntry entry;
  final VoidCallback onDuplicate;
  final VoidCallback onRename;
  final VoidCallback onMove;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final color = entryColor(entry, scheme);
    final details = viewModel.inspectedDetails;
    final preview = viewModel.inspectedPreview;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Preview box (image / text / icon)
        Container(
          constraints: const BoxConstraints(minHeight: 132, maxHeight: 240),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: _buildPreviewContent(context, color, preview),
        ),
        const SizedBox(height: 14),
        Text(
          entry.name,
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _Badge(
              label: entry.isDirectory
                  ? 'FOLDER'
                  : (entry.extension.isNotEmpty
                      ? entry.extension.substring(1).toUpperCase()
                      : entry.category.toUpperCase()),
              color: color,
            ),
            if (entry.isHidden)
              _Badge(label: 'HIDDEN', color: scheme.onSurfaceVariant),
            if (entry.isSymlink)
              _Badge(label: 'SYMLINK', color: scheme.tertiary),
          ],
        ),
        const SizedBox(height: 14),
        // Quick actions
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ActionChip(
              avatar: const Icon(Icons.copy_all_outlined, size: 15),
              label: const Text('Duplicate'),
              onPressed: viewModel.isMutating ? null : onDuplicate,
            ),
            ActionChip(
              avatar: const Icon(Icons.drive_file_rename_outline, size: 15),
              label: const Text('Rename'),
              onPressed: viewModel.isMutating ? null : onRename,
            ),
            ActionChip(
              avatar: const Icon(Icons.drive_file_move_outlined, size: 15),
              label: const Text('Move'),
              onPressed: viewModel.isMutating ? null : onMove,
            ),
            ActionChip(
              avatar: Icon(Icons.delete_outline_rounded,
                  size: 15, color: scheme.error),
              label: Text('Delete', style: TextStyle(color: scheme.error)),
              onPressed: viewModel.isMutating ? null : onDelete,
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 12),
        Text(
          'PROPERTIES',
          style: textTheme.labelSmall?.copyWith(
            letterSpacing: 0.9,
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        if (entry.isDirectory && details != null) ...[
          _MetaRow(
            label: 'Total Size',
            value:
                '${formatBytes(details.totalSize ?? 0)}${details.sizeTruncated ? '+' : ''}',
          ),
          _MetaRow(
            label: 'Contains',
            value:
                '${details.fileCount ?? 0} files, ${details.folderCount ?? 0} folders',
          ),
        ] else
          _MetaRow(label: 'Size', value: formatBytes(entry.size)),
        _MetaRow(label: 'Modified', value: formatTimestamp(entry.modifiedAt)),
        _MetaRow(label: 'Created', value: formatTimestamp(entry.createdAt)),
        if (entry.mimeType != null && entry.mimeType!.isNotEmpty)
          _MetaRow(label: 'MIME', value: entry.mimeType!),
        if (preview != null && preview.kind == 'text')
          _MetaRow(
            label: 'Lines',
            value: '${preview.lineCount}${preview.truncated ? '+' : ''}',
          ),
        _MetaRow(label: 'Location', value: entry.parentPath),
        if (viewModel.inspectorError != null) ...[
          const SizedBox(height: 10),
          Text(
            viewModel.inspectorError!,
            style: textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
        ],
      ],
    );
  }

  Widget _buildPreviewContent(
    BuildContext context,
    Color color,
    FilePreview? preview,
  ) {
    final scheme = Theme.of(context).colorScheme;
    if (viewModel.isLoadingInspector) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (preview != null && preview.kind == 'image') {
      return Image.network(
        viewModel.rawFileUrl(entry.path),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Center(
          child: Icon(entryIcon(entry), size: 54, color: color),
        ),
      );
    }
    if (preview != null &&
        preview.kind == 'text' &&
        preview.content != null) {
      final snippet = preview.content!.isEmpty
          ? '(Empty file)'
          : preview.content!;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(10),
        child: SelectableText(
          snippet,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            height: 1.4,
            color: scheme.onSurface,
          ),
        ),
      );
    }
    return Center(
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(entryIcon(entry), size: 38, color: color),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

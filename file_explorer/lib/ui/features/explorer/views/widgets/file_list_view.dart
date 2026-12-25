import 'package:flutter/material.dart';

import '../../../../../domain/models/explorer_options.dart';
import '../../../../../domain/models/fs_entry.dart';
import '../../../../core/utils/formatters.dart';
import '../../view_models/file_explorer_view_model.dart';

/// Sortable tabular list view for directory entries.
class FileListView extends StatelessWidget {
  const FileListView({
    super.key,
    required this.viewModel,
    required this.onOpenFolder,
    required this.onDuplicate,
    required this.onRename,
    required this.onMove,
    required this.onDelete,
  });

  final FileExplorerViewModel viewModel;
  final ValueChanged<FsEntry> onOpenFolder;
  final ValueChanged<FsEntry> onDuplicate;
  final ValueChanged<FsEntry> onRename;
  final ValueChanged<FsEntry> onMove;
  final ValueChanged<FsEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = viewModel.entries;
    final allSelected =
        entries.isNotEmpty && viewModel.selectedPaths.length == entries.length;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(
              bottom: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Checkbox(
                  value: allSelected
                      ? true
                      : (viewModel.selectedPaths.isNotEmpty ? null : false),
                  tristate: true,
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) {
                    if (allSelected) {
                      viewModel.clearSelection();
                    } else {
                      viewModel.selectAll();
                    }
                  },
                ),
              ),
              Expanded(
                flex: 5,
                child: _SortableHeader(
                  label: 'Name',
                  field: SortField.name,
                  viewModel: viewModel,
                ),
              ),
              Expanded(
                flex: 2,
                child: _SortableHeader(
                  label: 'Modified',
                  field: SortField.modified,
                  viewModel: viewModel,
                ),
              ),
              Expanded(
                flex: 1,
                child: _SortableHeader(
                  label: 'Type',
                  field: SortField.type,
                  viewModel: viewModel,
                ),
              ),
              Expanded(
                flex: 1,
                child: _SortableHeader(
                  label: 'Size',
                  field: SortField.size,
                  viewModel: viewModel,
                  alignRight: true,
                ),
              ),
              const SizedBox(width: 44),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: entries.length,
            separatorBuilder: (_, __) => Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.35),
            ),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final isSelected = viewModel.selectedPaths.contains(entry.path);
              return _FileRow(
                entry: entry,
                isSelected: isSelected,
                showRelativePath: viewModel.recursiveSearch,
                onToggleSelect: () => viewModel.toggleSelection(entry.path),
                onTap: () {
                  if (entry.isDirectory) {
                    onOpenFolder(entry);
                  } else {
                    viewModel.toggleSelection(entry.path);
                  }
                },
                onDuplicate: () => onDuplicate(entry),
                onRename: () => onRename(entry),
                onMove: () => onMove(entry),
                onDelete: () => onDelete(entry),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SortableHeader extends StatelessWidget {
  const _SortableHeader({
    required this.label,
    required this.field,
    required this.viewModel,
    this.alignRight = false,
  });

  final String label;
  final SortField field;
  final FileExplorerViewModel viewModel;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isActive = viewModel.sortField == field;

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => viewModel.setSort(field),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisAlignment:
              alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                color: isActive ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            if (isActive) ...[
              const SizedBox(width: 4),
              Icon(
                viewModel.sortDirection == SortDirection.asc
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 13,
                color: scheme.primary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.entry,
    required this.isSelected,
    required this.showRelativePath,
    required this.onToggleSelect,
    required this.onTap,
    required this.onDuplicate,
    required this.onRename,
    required this.onMove,
    required this.onDelete,
  });

  final FsEntry entry;
  final bool isSelected;
  final bool showRelativePath;
  final VoidCallback onToggleSelect;
  final VoidCallback onTap;
  final VoidCallback onDuplicate;
  final VoidCallback onRename;
  final VoidCallback onMove;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final typeLabel = entry.isDirectory
        ? 'Folder'
        : (entry.extension.isNotEmpty
            ? entry.extension.substring(1).toUpperCase()
            : entry.category);

    return Material(
      color: isSelected
          ? scheme.primaryContainer.withValues(alpha: 0.35)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Checkbox(
                  value: isSelected,
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) => onToggleSelect(),
                ),
              ),
              Expanded(
                flex: 5,
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: entryColor(entry, scheme).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        entryIcon(entry),
                        size: 18,
                        color: entryColor(entry, scheme),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            entry.name,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: entry.isDirectory
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: entry.isHidden
                                  ? scheme.onSurfaceVariant
                                  : scheme.onSurface,
                            ),
                          ),
                          if (showRelativePath &&
                              entry.relativePath.isNotEmpty)
                            Text(
                              entry.relativePath,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  formatTimestamp(entry.modifiedAt),
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                flex: 1,
                child: Text(
                  typeLabel,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                flex: 1,
                child: Text(
                  entry.isDirectory ? '—' : formatBytes(entry.size),
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                child: PopupMenuButton<String>(
                  tooltip: 'Actions',
                  icon: const Icon(Icons.more_vert_rounded, size: 18),
                  onSelected: (value) {
                    switch (value) {
                      case 'open':
                        onTap();
                      case 'duplicate':
                        onDuplicate();
                      case 'rename':
                        onRename();
                      case 'move':
                        onMove();
                      case 'delete':
                        onDelete();
                    }
                  },
                  itemBuilder: (context) => [
                    if (entry.isDirectory)
                      const PopupMenuItem(
                        value: 'open',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.folder_open_rounded, size: 18),
                          title: Text('Open'),
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'duplicate',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.copy_all_outlined, size: 18),
                        title: Text('Duplicate'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'rename',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.drive_file_rename_outline, size: 18),
                        title: Text('Rename'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'move',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.drive_file_move_outlined, size: 18),
                        title: Text('Move to...'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.delete_outline_rounded,
                            size: 18, color: scheme.error),
                        title: Text(
                          'Delete',
                          style: TextStyle(color: scheme.error),
                        ),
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

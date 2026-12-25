import 'package:flutter/material.dart';

import '../../../../../domain/models/fs_entry.dart';
import '../../../../core/utils/formatters.dart';
import '../../view_models/file_explorer_view_model.dart';

/// Adaptive card grid view for directory entries.
class FileGridView extends StatelessWidget {
  const FileGridView({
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
    final textTheme = Theme.of(context).textTheme;
    final entries = viewModel.entries;

    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 190,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.98,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final isSelected = viewModel.selectedPaths.contains(entry.path);

        return Card(
          clipBehavior: Clip.antiAlias,
          color: isSelected
              ? scheme.primaryContainer.withValues(alpha: 0.45)
              : scheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isSelected
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.55),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: InkWell(
            onTap: () {
              if (entry.isDirectory) {
                onOpenFolder(entry);
              } else {
                viewModel.toggleSelection(entry.path);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Checkbox(
                        value: isSelected,
                        visualDensity: VisualDensity.compact,
                        onChanged: (_) => viewModel.toggleSelection(entry.path),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Actions',
                        iconSize: 18,
                        padding: EdgeInsets.zero,
                        onSelected: (value) {
                          switch (value) {
                            case 'open':
                              onOpenFolder(entry);
                            case 'duplicate':
                              onDuplicate(entry);
                            case 'rename':
                              onRename(entry);
                            case 'move':
                              onMove(entry);
                            case 'delete':
                              onDelete(entry);
                          }
                        },
                        itemBuilder: (context) => [
                          if (entry.isDirectory)
                            const PopupMenuItem(
                              value: 'open',
                              child: Text('Open'),
                            ),
                          const PopupMenuItem(
                            value: 'duplicate',
                            child: Text('Duplicate'),
                          ),
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename'),
                          ),
                          const PopupMenuItem(
                            value: 'move',
                            child: Text('Move to...'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              'Delete',
                              style: TextStyle(color: scheme.error),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: entryColor(entry, scheme)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          entryIcon(entry),
                          size: 34,
                          color: entryColor(entry, scheme),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    entry.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: entry.isHidden
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.isDirectory ? 'Folder' : formatBytes(entry.size),
                    textAlign: TextAlign.center,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

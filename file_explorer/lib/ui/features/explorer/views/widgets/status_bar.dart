import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../view_models/file_explorer_view_model.dart';

/// Bottom status bar showing item counts, total visible size, and bulk actions.
class StatusBar extends StatelessWidget {
  const StatusBar({
    super.key,
    required this.viewModel,
    required this.onDuplicateSelected,
    required this.onMoveSelected,
    required this.onDeleteSelected,
  });

  final FileExplorerViewModel viewModel;
  final VoidCallback onDuplicateSelected;
  final VoidCallback onMoveSelected;
  final VoidCallback onDeleteSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final listing = viewModel.listing;
    final selectedCount = viewModel.selectedPaths.length;

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      child: Row(
        children: [
          if (selectedCount > 0) ...[
            Icon(Icons.check_circle_outline_rounded,
                size: 16, color: scheme.primary),
            const SizedBox(width: 6),
            Text(
              '$selectedCount selected',
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: viewModel.isMutating ? null : onDuplicateSelected,
              icon: const Icon(Icons.copy_all_outlined, size: 16),
              label: const Text('Duplicate'),
            ),
            TextButton.icon(
              onPressed: viewModel.isMutating ? null : onMoveSelected,
              icon: const Icon(Icons.drive_file_move_outlined, size: 16),
              label: const Text('Move'),
            ),
            TextButton.icon(
              onPressed: viewModel.isMutating ? null : onDeleteSelected,
              icon: Icon(Icons.delete_outline_rounded,
                  size: 16, color: scheme.error),
              label: Text('Delete', style: TextStyle(color: scheme.error)),
            ),
            TextButton(
              onPressed: viewModel.clearSelection,
              child: const Text('Clear'),
            ),
          ] else if (listing != null) ...[
            Text(
              '${listing.totalCount} item${listing.totalCount == 1 ? '' : 's'}'
              ' (${listing.folderCount} folder${listing.folderCount == 1 ? '' : 's'}, '
              '${listing.fileCount} file${listing.fileCount == 1 ? '' : 's'})',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (listing.totalCount != listing.unfilteredCount) ...[
              const SizedBox(width: 8),
              Text(
                '· filtered from ${listing.unfilteredCount}',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (listing.totalFileBytes > 0) ...[
              const SizedBox(width: 8),
              Text(
                '· ${formatBytes(listing.totalFileBytes)}',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (listing.truncated) ...[
              const SizedBox(width: 8),
              Text(
                '· capped at ${listing.totalCount} matches',
                style: textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
          ],
          const Spacer(),
          if (viewModel.isMutating) ...[
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              'Applying changes...',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ] else if (viewModel.recursiveSearch) ...[
            Icon(Icons.account_tree_outlined,
                size: 14, color: scheme.primary),
            const SizedBox(width: 4),
            Text(
              'Recursive',
              style: textTheme.labelSmall?.copyWith(color: scheme.primary),
            ),
          ],
        ],
      ),
    );
  }
}

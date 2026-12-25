import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../../../domain/models/directory_listing.dart';
import '../../../../../domain/models/fs_entry.dart';
import '../../view_models/file_explorer_view_model.dart';

/// Interactive folder picker dialog for moving files and folders.
class MoveDialog extends StatefulWidget {
  const MoveDialog({
    super.key,
    required this.viewModel,
    required this.entriesToMove,
  });

  final FileExplorerViewModel viewModel;
  final List<FsEntry> entriesToMove;

  @override
  State<MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<MoveDialog> {
  DirectoryListing? _listing;
  bool _isLoading = true;
  String? _error;

  late final Set<String> _blockedSourcePaths;

  @override
  void initState() {
    super.initState();
    _blockedSourcePaths = widget.entriesToMove
        .where((e) => e.isDirectory)
        .map((e) => p.normalize(e.path))
        .toSet();
    _browse(widget.viewModel.currentPath);
  }

  bool _isInvalidDestination(String candidatePath) {
    final normalizedCandidate = p.normalize(candidatePath);
    for (final src in _blockedSourcePaths) {
      if (p.equals(src, normalizedCandidate) ||
          p.isWithin(src, normalizedCandidate)) {
        return true;
      }
    }
    return false;
  }

  Future<void> _browse(String? path) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result = await widget.viewModel.listFoldersForPicker(path);
      if (!mounted) return;
      setState(() {
        _listing = result;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final listing = _listing;
    final currentDest = listing?.currentPath ?? '';
    final canMoveHere = currentDest.isNotEmpty &&
        !_isInvalidDestination(currentDest) &&
        !_isLoading;

    final title = widget.entriesToMove.length == 1
        ? 'Move "${widget.entriesToMove.first.name}"'
        : 'Move ${widget.entriesToMove.length} items';

    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 460,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Up',
                  visualDensity: VisualDensity.compact,
                  onPressed: listing?.parentPath != null
                      ? () => _browse(listing!.parentPath)
                      : null,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color:
                          scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      currentDest.isEmpty ? 'Loading...' : currentDest,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                _error!,
                                style: TextStyle(color: scheme.error),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : (listing == null || listing.entries.isEmpty)
                            ? Center(
                                child: Text(
                                  'No subfolders here.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: scheme.onSurfaceVariant),
                                ),
                              )
                            : ListView.builder(
                                itemCount: listing.entries.length,
                                itemBuilder: (context, index) {
                                  final folder = listing.entries[index];
                                  final blocked =
                                      _isInvalidDestination(folder.path);
                                  return ListTile(
                                    dense: true,
                                    enabled: !blocked,
                                    leading: Icon(
                                      Icons.folder_rounded,
                                      size: 20,
                                      color: blocked
                                          ? scheme.outline
                                          : const Color(0xFFD97706),
                                    ),
                                    title: Text(
                                      folder.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: blocked
                                        ? const Text('Cannot move into itself')
                                        : null,
                                    trailing: blocked
                                        ? null
                                        : const Icon(
                                            Icons.chevron_right_rounded,
                                            size: 18,
                                          ),
                                    onTap: blocked
                                        ? null
                                        : () => _browse(folder.path),
                                  );
                                },
                              ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: canMoveHere
              ? () => Navigator.of(context).pop(currentDest)
              : null,
          icon: const Icon(Icons.drive_file_move_outlined, size: 18),
          label: const Text('Move Here'),
        ),
      ],
    );
  }
}

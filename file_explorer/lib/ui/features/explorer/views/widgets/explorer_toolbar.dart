import 'package:flutter/material.dart';

import '../../../../../domain/models/explorer_options.dart';
import '../../view_models/file_explorer_view_model.dart';

/// Search, filter, sort, view mode, and create actions toolbar.
class ExplorerToolbar extends StatefulWidget {
  const ExplorerToolbar({
    super.key,
    required this.viewModel,
    required this.onCreateFolder,
    required this.onCreateFile,
  });

  final FileExplorerViewModel viewModel;
  final VoidCallback onCreateFolder;
  final VoidCallback onCreateFile;

  @override
  State<ExplorerToolbar> createState() => _ExplorerToolbarState();
}

class _ExplorerToolbarState extends State<ExplorerToolbar> {
  late final TextEditingController _searchController;
  late final TextEditingController _extController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.viewModel.searchQuery,
    );
    _extController = TextEditingController(
      text: widget.viewModel.extensionFilter,
    );
  }

  @override
  void didUpdateWidget(covariant ExplorerToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.viewModel.searchQuery.isEmpty &&
        _searchController.text.isNotEmpty) {
      _searchController.clear();
    }
    if (widget.viewModel.extensionFilter.isEmpty &&
        _extController.text.isNotEmpty) {
      _extController.clear();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _extController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final scheme = Theme.of(context).colorScheme;
    final hasCurrentDir = vm.currentPath.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                controller: _searchController,
                onChanged: vm.setSearchQuery,
                decoration: InputDecoration(
                  hintText: vm.recursiveSearch
                      ? 'Search subfolders...'
                      : 'Search current folder...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            vm.setSearchQuery('');
                          },
                        )
                      : null,
                ),
              ),
            ),
            FilterChip(
              label: const Text('Subfolders'),
              selected: vm.recursiveSearch,
              avatar: const Icon(Icons.account_tree_outlined, size: 15),
              onSelected: vm.setRecursiveSearch,
            ),
            SizedBox(
              width: 118,
              child: TextField(
                controller: _extController,
                onSubmitted: vm.setExtensionFilter,
                decoration: InputDecoration(
                  hintText: '.ext (e.g. pdf)',
                  prefixIcon: const Icon(Icons.filter_alt_outlined, size: 16),
                  suffixIcon: _extController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear extension filter',
                          icon: const Icon(Icons.close_rounded, size: 14),
                          onPressed: () {
                            _extController.clear();
                            vm.setExtensionFilter('');
                          },
                        )
                      : null,
                ),
              ),
            ),
            PopupMenuButton<SortField>(
              tooltip: 'Sort by',
              onSelected: vm.setSort,
              itemBuilder: (context) => [
                for (final field in SortField.values)
                  CheckedPopupMenuItem<SortField>(
                    value: field,
                    checked: vm.sortField == field,
                    child: Text(field.label),
                  ),
              ],
              child: Chip(
                avatar: const Icon(Icons.sort_rounded, size: 16),
                label: Text('Sort: ${vm.sortField.label}'),
              ),
            ),
            IconButton.outlined(
              tooltip: vm.sortDirection == SortDirection.asc
                  ? 'Ascending (click for descending)'
                  : 'Descending (click for ascending)',
              visualDensity: VisualDensity.compact,
              onPressed: vm.toggleSortDirection,
              icon: Icon(
                vm.sortDirection == SortDirection.asc
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 17,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Display options',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (value) {
                switch (value) {
                  case 'hidden':
                    vm.setIncludeHidden(!vm.includeHidden);
                  case 'folders_first':
                    vm.setFoldersFirst(!vm.foldersFirst);
                }
              },
              itemBuilder: (context) => [
                CheckedPopupMenuItem<String>(
                  value: 'hidden',
                  checked: vm.includeHidden,
                  child: const Text('Show hidden items'),
                ),
                CheckedPopupMenuItem<String>(
                  value: 'folders_first',
                  checked: vm.foldersFirst,
                  child: const Text('Folders first'),
                ),
              ],
            ),
            SegmentedButton<ExplorerViewMode>(
              segments: const [
                ButtonSegment(
                  value: ExplorerViewMode.list,
                  icon: Icon(Icons.view_list_rounded, size: 17),
                  tooltip: 'List view',
                ),
                ButtonSegment(
                  value: ExplorerViewMode.grid,
                  icon: Icon(Icons.grid_view_rounded, size: 17),
                  tooltip: 'Grid view',
                ),
              ],
              selected: {vm.viewMode},
              showSelectedIcon: false,
              onSelectionChanged: (selection) => vm.setViewMode(selection.first),
            ),
            FilledButton.tonalIcon(
              onPressed: hasCurrentDir ? widget.onCreateFolder : null,
              icon: const Icon(Icons.create_new_folder_outlined, size: 17),
              label: const Text('New Folder'),
            ),
            OutlinedButton.icon(
              onPressed: hasCurrentDir ? widget.onCreateFile : null,
              icon: const Icon(Icons.note_add_outlined, size: 17),
              label: const Text('New File'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final type in EntryFilterType.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(type.label),
                    visualDensity: VisualDensity.compact,
                    selected: vm.filterType == type,
                    onSelected: (_) => vm.setFilterType(type),
                  ),
                ),
              if (vm.hasActiveFilters)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: TextButton.icon(
                    onPressed: () {
                      _searchController.clear();
                      _extController.clear();
                      vm.clearFilters();
                    },
                    icon: Icon(
                      Icons.filter_alt_off_outlined,
                      size: 15,
                      color: scheme.error,
                    ),
                    label: Text(
                      'Reset Filters',
                      style: TextStyle(color: scheme.error, fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

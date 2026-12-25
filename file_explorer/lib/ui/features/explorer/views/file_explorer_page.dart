import 'package:flutter/material.dart';

import '../../../../domain/models/explorer_options.dart';
import '../../../../domain/models/fs_entry.dart';
import '../view_models/file_explorer_view_model.dart';
import 'widgets/backend_settings_dialog.dart';
import 'widgets/breadcrumb_bar.dart';
import 'widgets/create_rename_dialog.dart';
import 'widgets/delete_confirm_dialog.dart';
import 'widgets/explorer_sidebar.dart';
import 'widgets/explorer_toolbar.dart';
import 'widgets/file_grid_view.dart';
import 'widgets/file_list_view.dart';
import 'widgets/inspector_panel.dart';
import 'widgets/move_dialog.dart';
import 'widgets/status_bar.dart';

const double _kSidebarBreakpoint = 760.0;
const double _kInspectorBreakpoint = 1080.0;

/// Main responsive screen for browsing and managing local files.
class FileExplorerPage extends StatefulWidget {
  const FileExplorerPage({
    super.key,
    required this.viewModel,
    required this.themeMode,
    required this.onToggleTheme,
  });

  final FileExplorerViewModel viewModel;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  @override
  State<FileExplorerPage> createState() => _FileExplorerPageState();
}

class _FileExplorerPageState extends State<FileExplorerPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  FileExplorerViewModel get _vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    _vm.initialize();
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? scheme.error : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleCreateFolder() async {
    final result = await showDialog<CreateRenameResult>(
      context: context,
      builder: (_) => const CreateRenameDialog(
        title: 'New Folder',
        label: 'Folder name',
        confirmLabel: 'Create',
      ),
    );
    if (result == null) return;
    try {
      final message = await _vm.createFolder(result.name);
      if (message != null) _showMessage(message);
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _handleCreateFile() async {
    final result = await showDialog<CreateRenameResult>(
      context: context,
      builder: (_) => const CreateRenameDialog(
        title: 'New File',
        label: 'File name',
        confirmLabel: 'Create',
        showContentField: true,
      ),
    );
    if (result == null) return;
    try {
      final message = await _vm.createFile(
        result.name,
        content: result.content,
      );
      if (message != null) _showMessage(message);
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _handleRename(FsEntry entry) async {
    final result = await showDialog<CreateRenameResult>(
      context: context,
      builder: (_) => CreateRenameDialog(
        title: 'Rename "${entry.name}"',
        label: 'New name',
        confirmLabel: 'Rename',
        initialName: entry.name,
      ),
    );
    if (result == null || result.name == entry.name) return;
    try {
      final message = await _vm.renameEntry(entry, result.name);
      if (message != null) _showMessage(message);
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _handleDuplicate(List<FsEntry> entries) async {
    if (entries.isEmpty) return;
    try {
      final message = await _vm.duplicateEntries(entries);
      if (message != null) _showMessage(message);
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _handleMove(List<FsEntry> entries) async {
    if (entries.isEmpty) return;
    final destination = await showDialog<String>(
      context: context,
      builder: (_) => MoveDialog(
        viewModel: _vm,
        entriesToMove: entries,
      ),
    );
    if (destination == null || destination.isEmpty) return;
    try {
      final message = await _vm.moveEntries(entries, destination);
      if (message != null) _showMessage(message);
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _handleDelete(List<FsEntry> entries) async {
    if (entries.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteConfirmDialog(entries: entries),
    );
    if (confirmed != true) return;
    try {
      final message = await _vm.deleteEntries(entries);
      if (message != null) _showMessage(message);
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _handleOpenSettings() async {
    final result = await showDialog<BackendSettingsResult>(
      context: context,
      builder: (_) => BackendSettingsDialog(
        initialUrl: _vm.backendUrl,
        initialToken: _vm.authToken,
      ),
    );
    if (result == null) return;
    await _vm.reconnect(
      baseUrl: result.baseUrl,
      authToken: result.authToken,
    );
  }

  Widget _buildContent(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final error = _vm.errorMessage;

    if (_vm.isLoading && _vm.listing == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (error != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off_rounded, size: 48, color: scheme.error),
                const SizedBox(height: 12),
                Text(
                  'Unable to load directory',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _vm.listing == null
                          ? _vm.initialize
                          : _vm.refresh,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _handleOpenSettings,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('Server Settings'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_vm.entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _vm.hasActiveFilters
                  ? Icons.search_off_rounded
                  : Icons.folder_open_rounded,
              size: 52,
              color: scheme.outline,
            ),
            const SizedBox(height: 10),
            Text(
              _vm.hasActiveFilters
                  ? 'No items match your search or filters.'
                  : 'This folder is empty.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            if (_vm.hasActiveFilters) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _vm.clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
                label: const Text('Clear Filters'),
              ),
            ],
          ],
        ),
      );
    }

    return Stack(
      children: [
        if (_vm.viewMode == ExplorerViewMode.list)
          FileListView(
            viewModel: _vm,
            onOpenFolder: (entry) => _vm.navigateTo(entry.path),
            onDuplicate: (entry) => _handleDuplicate([entry]),
            onRename: _handleRename,
            onMove: (entry) => _handleMove([entry]),
            onDelete: (entry) => _handleDelete([entry]),
          )
        else
          FileGridView(
            viewModel: _vm,
            onOpenFolder: (entry) => _vm.navigateTo(entry.path),
            onDuplicate: (entry) => _handleDuplicate([entry]),
            onRename: _handleRename,
            onMove: (entry) => _handleMove([entry]),
            onDelete: (entry) => _handleDelete([entry]),
          ),
        if (_vm.isLoading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.themeMode == ThemeMode.dark ||
        (widget.themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);

    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= _kSidebarBreakpoint;
            final canShowInspector =
                constraints.maxWidth >= _kInspectorBreakpoint;

            final mainPane = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                  child: Row(
                    children: [
                      if (!isWide)
                        IconButton(
                          tooltip: 'Locations',
                          icon: const Icon(Icons.menu_rounded),
                          onPressed: () =>
                              _scaffoldKey.currentState?.openDrawer(),
                        ),
                      Expanded(child: BreadcrumbBar(viewModel: _vm)),
                      const SizedBox(width: 6),
                      if (canShowInspector)
                        IconButton(
                          tooltip: _vm.showInspector
                              ? 'Hide details panel'
                              : 'Show details panel',
                          onPressed: _vm.toggleInspector,
                          icon: Icon(
                            _vm.showInspector
                                ? Icons.view_sidebar_rounded
                                : Icons.view_sidebar_outlined,
                            size: 20,
                          ),
                        ),
                      IconButton(
                        tooltip: isDark
                            ? 'Switch to light mode'
                            : 'Switch to dark mode',
                        onPressed: widget.onToggleTheme,
                        icon: Icon(
                          isDark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: ExplorerToolbar(
                    viewModel: _vm,
                    onCreateFolder: _handleCreateFolder,
                    onCreateFile: _handleCreateFile,
                  ),
                ),
                const Divider(),
                Expanded(child: _buildContent(context)),
                StatusBar(
                  viewModel: _vm,
                  onDuplicateSelected: () =>
                      _handleDuplicate(_vm.selectedEntries),
                  onMoveSelected: () => _handleMove(_vm.selectedEntries),
                  onDeleteSelected: () => _handleDelete(_vm.selectedEntries),
                ),
              ],
            );

            return Scaffold(
              key: _scaffoldKey,
              drawer: isWide
                  ? null
                  : Drawer(
                      child: SafeArea(
                        child: ExplorerSidebar(
                          viewModel: _vm,
                          onOpenSettings: () {
                            Navigator.of(context).pop();
                            _handleOpenSettings();
                          },
                          onLocationSelected: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ),
              body: SafeArea(
                child: isWide
                    ? Row(
                        children: [
                          ExplorerSidebar(
                            viewModel: _vm,
                            onOpenSettings: _handleOpenSettings,
                          ),
                          const VerticalDivider(),
                          Expanded(child: mainPane),
                          if (canShowInspector && _vm.showInspector) ...[
                            const VerticalDivider(),
                            InspectorPanel(
                              viewModel: _vm,
                              onDuplicate: (e) => _handleDuplicate([e]),
                              onRename: _handleRename,
                              onMove: (e) => _handleMove([e]),
                              onDelete: (e) => _handleDelete([e]),
                              onClose: _vm.toggleInspector,
                            ),
                          ],
                        ],
                      )
                    : mainPane,
              ),
            );
          },
        );
      },
    );
  }
}

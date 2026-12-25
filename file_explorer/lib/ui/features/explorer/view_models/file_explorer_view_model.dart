import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../../data/repositories/file_explorer_repository.dart';
import '../../../../domain/models/directory_listing.dart';
import '../../../../domain/models/explorer_options.dart';
import '../../../../domain/models/fs_entry.dart';

/// Presentation state manager (MVVM ViewModel) for the File Explorer screen.
class FileExplorerViewModel extends ChangeNotifier {
  FileExplorerViewModel({required FileExplorerRepository repository})
      : _repository = repository;

  final FileExplorerRepository _repository;

  Timer? _searchDebounce;
  int _activeRequestId = 0;

  BackendHealth? _health;
  BackendHealth? get health => _health;

  List<RootLocation> _roots = const [];
  List<RootLocation> get roots => _roots;

  DirectoryListing? _listing;
  DirectoryListing? get listing => _listing;

  List<FsEntry> get entries => _listing?.entries ?? const [];
  String get currentPath => _listing?.currentPath ?? '';
  String? get parentPath => _listing?.parentPath;
  String get rootPath => _listing?.rootPath ?? _health?.root ?? '';
  List<BreadcrumbItem> get breadcrumbs => _listing?.breadcrumbs ?? const [];

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isMutating = false;
  bool get isMutating => _isMutating;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  bool _recursiveSearch = false;
  bool get recursiveSearch => _recursiveSearch;

  EntryFilterType _filterType = EntryFilterType.all;
  EntryFilterType get filterType => _filterType;

  String _extensionFilter = '';
  String get extensionFilter => _extensionFilter;

  bool _includeHidden = false;
  bool get includeHidden => _includeHidden;

  SortField _sortField = SortField.name;
  SortField get sortField => _sortField;

  SortDirection _sortDirection = SortDirection.asc;
  SortDirection get sortDirection => _sortDirection;

  bool _foldersFirst = true;
  bool get foldersFirst => _foldersFirst;

  ExplorerViewMode _viewMode = ExplorerViewMode.list;
  ExplorerViewMode get viewMode => _viewMode;

  bool _showInspector = true;
  bool get showInspector => _showInspector;

  FsEntry? _inspectedEntry;
  FsEntry? get inspectedEntry => _inspectedEntry;

  EntryDetails? _inspectedDetails;
  EntryDetails? get inspectedDetails => _inspectedDetails;

  FilePreview? _inspectedPreview;
  FilePreview? get inspectedPreview => _inspectedPreview;

  bool _isLoadingInspector = false;
  bool get isLoadingInspector => _isLoadingInspector;

  String? _inspectorError;
  String? get inspectorError => _inspectorError;

  int _inspectorRequestId = 0;

  String rawFileUrl(String path, {bool download = false}) =>
      _repository.rawFileUrl(path, download: download);

  final Set<String> _selectedPaths = <String>{};
  Set<String> get selectedPaths => Set.unmodifiable(_selectedPaths);

  List<FsEntry> get selectedEntries =>
      entries.where((e) => _selectedPaths.contains(e.path)).toList();

  final List<String> _history = <String>[];
  int _historyIndex = -1;

  bool get canGoBack => _historyIndex > 0;
  bool get canGoForward => _historyIndex >= 0 && _historyIndex < _history.length - 1;
  bool get canGoUp => parentPath != null && parentPath!.isNotEmpty;

  String get backendUrl => _repository.baseUrl;
  String? get authToken => _repository.authToken;

  bool get hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _filterType != EntryFilterType.all ||
      _extensionFilter.trim().isNotEmpty;

  /// Bootstraps backend health, shortcut roots, and the initial directory listing.
  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _health = await _repository.checkHealth();
      _roots = await _repository.getRoots();
      await _loadListing(path: _health?.root, recordHistory: true);
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Updates the backend URL/token and reconnects cleanly.
  Future<void> reconnect({
    required String baseUrl,
    String? authToken,
  }) async {
    _repository.configureBackend(baseUrl: baseUrl, authToken: authToken);
    _history.clear();
    _historyIndex = -1;
    _selectedPaths.clear();
    _listing = null;
    await initialize();
  }

  Future<void> navigateTo(String path) async {
    _selectedPaths.clear();
    await _loadListing(path: path, recordHistory: true);
  }

  Future<void> goBack() async {
    if (!canGoBack) return;
    _historyIndex--;
    _selectedPaths.clear();
    await _loadListing(path: _history[_historyIndex], recordHistory: false);
  }

  Future<void> goForward() async {
    if (!canGoForward) return;
    _historyIndex++;
    _selectedPaths.clear();
    await _loadListing(path: _history[_historyIndex], recordHistory: false);
  }

  Future<void> goUp() async {
    final target = parentPath;
    if (target == null || target.isEmpty) return;
    await navigateTo(target);
  }

  Future<void> refresh() async {
    await _loadListing(
      path: currentPath.isEmpty ? null : currentPath,
      recordHistory: false,
    );
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();

    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      _selectedPaths.clear();
      _loadListing(
        path: currentPath.isEmpty ? null : currentPath,
        recordHistory: false,
      );
    });
  }

  Future<void> setRecursiveSearch(bool enabled) async {
    if (_recursiveSearch == enabled) return;
    _recursiveSearch = enabled;
    _selectedPaths.clear();
    await refresh();
  }

  Future<void> setFilterType(EntryFilterType type) async {
    if (_filterType == type) return;
    _filterType = type;
    _selectedPaths.clear();
    await refresh();
  }

  Future<void> setExtensionFilter(String extension) async {
    final normalized = extension.trim();
    if (_extensionFilter == normalized) return;
    _extensionFilter = normalized;
    _selectedPaths.clear();
    await refresh();
  }

  Future<void> clearFilters() async {
    _searchDebounce?.cancel();
    _searchQuery = '';
    _filterType = EntryFilterType.all;
    _extensionFilter = '';
    _selectedPaths.clear();
    await refresh();
  }

  Future<void> setIncludeHidden(bool include) async {
    if (_includeHidden == include) return;
    _includeHidden = include;
    _selectedPaths.clear();
    await refresh();
  }

  Future<void> setSort(SortField field, {SortDirection? direction}) async {
    if (_sortField == field && direction == null) {
      _sortDirection = _sortDirection.toggled;
    } else {
      _sortField = field;
      _sortDirection = direction ?? SortDirection.asc;
    }
    await refresh();
  }

  Future<void> toggleSortDirection() async {
    _sortDirection = _sortDirection.toggled;
    await refresh();
  }

  Future<void> setFoldersFirst(bool enabled) async {
    if (_foldersFirst == enabled) return;
    _foldersFirst = enabled;
    await refresh();
  }

  void setViewMode(ExplorerViewMode mode) {
    if (_viewMode == mode) return;
    _viewMode = mode;
    notifyListeners();
  }

  void toggleInspector() {
    _showInspector = !_showInspector;
    notifyListeners();
  }

  Future<void> inspectEntry(FsEntry? entry) async {
    _inspectedEntry = entry;
    _inspectedDetails = null;
    _inspectedPreview = null;
    _inspectorError = null;
    if (entry == null) {
      _isLoadingInspector = false;
      notifyListeners();
      return;
    }

    final reqId = ++_inspectorRequestId;
    _isLoadingInspector = true;
    notifyListeners();

    try {
      final details = await _repository.getEntryDetails(entry.path);
      if (reqId != _inspectorRequestId) return;
      _inspectedDetails = details;

      if (!entry.isDirectory) {
        final preview = await _repository.getFilePreview(entry.path);
        if (reqId != _inspectorRequestId) return;
        _inspectedPreview = preview;
      }
    } catch (e) {
      if (reqId != _inspectorRequestId) return;
      _inspectorError = e.toString();
    } finally {
      if (reqId == _inspectorRequestId) {
        _isLoadingInspector = false;
        notifyListeners();
      }
    }
  }

  void toggleSelection(String path) {
    if (_selectedPaths.contains(path)) {
      _selectedPaths.remove(path);
    } else {
      _selectedPaths.add(path);
      final match = entries.where((e) => e.path == path);
      if (match.isNotEmpty) {
        unawaited(inspectEntry(match.first));
      }
    }
    notifyListeners();
  }

  void selectAll() {
    _selectedPaths
      ..clear()
      ..addAll(entries.map((e) => e.path));
    notifyListeners();
  }

  void clearSelection() {
    if (_selectedPaths.isEmpty) return;
    _selectedPaths.clear();
    notifyListeners();
  }

  Future<DirectoryListing> listFoldersForPicker(String? path) {
    return _repository.listDirectory(
      path: path,
      filterType: EntryFilterType.folders,
      includeHidden: _includeHidden,
      sortField: SortField.name,
      sortDirection: SortDirection.asc,
    );
  }

  Future<String?> createFolder(String name) async {
    return _runMutation(() async {
      await _repository.createFolder(parentPath: currentPath, name: name);
      return 'Created folder "$name".';
    });
  }

  Future<String?> createFile(String name, {String content = ''}) async {
    return _runMutation(() async {
      await _repository.createFile(
        parentPath: currentPath,
        name: name,
        content: content,
      );
      return 'Created file "$name".';
    });
  }

  Future<String?> renameEntry(FsEntry entry, String newName) async {
    return _runMutation(() async {
      await _repository.renameEntry(path: entry.path, newName: newName);
      _selectedPaths.remove(entry.path);
      return 'Renamed "${entry.name}" to "$newName".';
    });
  }

  Future<String?> moveEntries(List<FsEntry> items, String destination) async {
    return _runMutation(() async {
      final moved = await _repository.moveEntries(
        sources: items.map((e) => e.path).toList(),
        destination: destination,
      );
      _selectedPaths.clear();
      final destName = p.basename(destination);
      return moved.length == 1
          ? 'Moved "${moved.first.name}" to "$destName".'
          : 'Moved ${moved.length} items to "$destName".';
    });
  }

  Future<String?> duplicateEntries(List<FsEntry> items) async {
    return _runMutation(() async {
      final copied = await _repository.copyEntries(
        sources: items.map((e) => e.path).toList(),
      );
      return copied.length == 1
          ? 'Duplicated as "${copied.first.name}".'
          : 'Duplicated ${copied.length} items.';
    });
  }

  Future<String?> deleteEntries(List<FsEntry> items) async {
    return _runMutation(() async {
      final count = await _repository.deleteEntries(
        paths: items.map((e) => e.path).toList(),
        recursive: true,
      );
      _selectedPaths.clear();
      return count == 1 ? 'Deleted "${items.first.name}".' : 'Deleted $count items.';
    });
  }

  Future<String?> _runMutation(Future<String> Function() action) async {
    _isMutating = true;
    notifyListeners();
    try {
      final message = await action();
      await _loadListing(
        path: currentPath.isEmpty ? null : currentPath,
        recordHistory: false,
      );
      return message;
    } catch (e) {
      rethrow;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> _loadListing({
    required String? path,
    required bool recordHistory,
  }) async {
    final requestId = ++_activeRequestId;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _repository.listDirectory(
        path: path,
        search: _searchQuery,
        filterType: _filterType,
        extensionFilter: _extensionFilter,
        includeHidden: _includeHidden,
        sortField: _sortField,
        sortDirection: _sortDirection,
        foldersFirst: _foldersFirst,
        recursive: _recursiveSearch,
      );
      if (requestId != _activeRequestId) return;

      _listing = result;
      // Drop selections for entries that are no longer visible.
      final visiblePaths = result.entries.map((e) => e.path).toSet();
      _selectedPaths.removeWhere((item) => !visiblePaths.contains(item));

      if (recordHistory) {
        if (_historyIndex < _history.length - 1) {
          _history.removeRange(_historyIndex + 1, _history.length);
        }
        if (_history.isEmpty || _history.last != result.currentPath) {
          _history.add(result.currentPath);
          _historyIndex = _history.length - 1;
        }
      }
    } catch (e) {
      if (requestId != _activeRequestId) return;
      _errorMessage = e.toString();
    } finally {
      if (requestId == _activeRequestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _repository.dispose();
    super.dispose();
  }
}

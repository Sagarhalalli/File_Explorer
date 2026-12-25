import '../../domain/models/directory_listing.dart';
import '../../domain/models/explorer_options.dart';
import '../../domain/models/fs_entry.dart';
import '../services/file_explorer_api_service.dart';

/// Repository contract decoupling the ViewModel from concrete transport details.
abstract class FileExplorerRepository {
  String get baseUrl;
  String? get authToken;

  void configureBackend({required String baseUrl, String? authToken});

  Future<BackendHealth> checkHealth();
  Future<List<RootLocation>> getRoots();
  Future<DirectoryListing> listDirectory({
    String? path,
    String search = '',
    EntryFilterType filterType = EntryFilterType.all,
    String extensionFilter = '',
    bool includeHidden = false,
    SortField sortField = SortField.name,
    SortDirection sortDirection = SortDirection.asc,
    bool foldersFirst = true,
    bool recursive = false,
  });
  String rawFileUrl(String path, {bool download = false});
  Future<EntryDetails> getEntryDetails(String path);
  Future<FilePreview> getFilePreview(String path);
  Future<List<FsEntry>> copyEntries({
    required List<String> sources,
    String? destination,
  });
  Future<DirectoryNode> getDirectoryTree({String? path, int depth = 2});
  Future<FsEntry> createFolder({
    required String parentPath,
    required String name,
  });
  Future<FsEntry> createFile({
    required String parentPath,
    required String name,
    String content = '',
  });
  Future<FsEntry> renameEntry({
    required String path,
    required String newName,
  });
  Future<List<FsEntry>> moveEntries({
    required List<String> sources,
    required String destination,
  });
  Future<int> deleteEntries({
    required List<String> paths,
    bool recursive = true,
  });
  void dispose();
}

/// Default implementation backed by [FileExplorerApiService].
class LocalApiFileExplorerRepository implements FileExplorerRepository {
  LocalApiFileExplorerRepository({required FileExplorerApiService apiService})
      : _apiService = apiService;

  final FileExplorerApiService _apiService;

  @override
  String get baseUrl => _apiService.baseUrl;

  @override
  String? get authToken => _apiService.authToken;

  @override
  void configureBackend({required String baseUrl, String? authToken}) {
    _apiService.updateConfig(baseUrl: baseUrl, authToken: authToken);
  }

  @override
  Future<BackendHealth> checkHealth() => _apiService.fetchHealth();

  @override
  Future<List<RootLocation>> getRoots() => _apiService.fetchRoots();

  @override
  Future<DirectoryListing> listDirectory({
    String? path,
    String search = '',
    EntryFilterType filterType = EntryFilterType.all,
    String extensionFilter = '',
    bool includeHidden = false,
    SortField sortField = SortField.name,
    SortDirection sortDirection = SortDirection.asc,
    bool foldersFirst = true,
    bool recursive = false,
  }) {
    return _apiService.listDirectory(
      path: path,
      search: search,
      filterType: filterType,
      extensionFilter: extensionFilter,
      includeHidden: includeHidden,
      sortField: sortField,
      sortDirection: sortDirection,
      foldersFirst: foldersFirst,
      recursive: recursive,
    );
  }

  @override
  String rawFileUrl(String path, {bool download = false}) =>
      _apiService.rawFileUrl(path, download: download);

  @override
  Future<EntryDetails> getEntryDetails(String path) =>
      _apiService.fetchEntryDetails(path);

  @override
  Future<FilePreview> getFilePreview(String path) =>
      _apiService.fetchFilePreview(path);

  @override
  Future<List<FsEntry>> copyEntries({
    required List<String> sources,
    String? destination,
  }) {
    return _apiService.copyEntries(sources: sources, destination: destination);
  }

  @override
  Future<DirectoryNode> getDirectoryTree({String? path, int depth = 2}) {
    return _apiService.fetchDirectoryTree(path: path, depth: depth);
  }

  @override
  Future<FsEntry> createFolder({
    required String parentPath,
    required String name,
  }) {
    return _apiService.createFolder(parentPath: parentPath, name: name);
  }

  @override
  Future<FsEntry> createFile({
    required String parentPath,
    required String name,
    String content = '',
  }) {
    return _apiService.createFile(
      parentPath: parentPath,
      name: name,
      content: content,
    );
  }

  @override
  Future<FsEntry> renameEntry({
    required String path,
    required String newName,
  }) {
    return _apiService.renameEntry(path: path, newName: newName);
  }

  @override
  Future<List<FsEntry>> moveEntries({
    required List<String> sources,
    required String destination,
  }) {
    return _apiService.moveEntries(sources: sources, destination: destination);
  }

  @override
  Future<int> deleteEntries({
    required List<String> paths,
    bool recursive = true,
  }) {
    return _apiService.deleteEntries(paths: paths, recursive: recursive);
  }

  @override
  void dispose() => _apiService.dispose();
}

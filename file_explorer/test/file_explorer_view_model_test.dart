import 'package:file_explorer/data/repositories/file_explorer_repository.dart';
import 'package:file_explorer/domain/models/directory_listing.dart';
import 'package:file_explorer/domain/models/explorer_options.dart';
import 'package:file_explorer/domain/models/fs_entry.dart';
import 'package:file_explorer/ui/features/explorer/view_models/file_explorer_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRepository implements FileExplorerRepository {
  _FakeRepository();

  String _baseUrl = 'http://127.0.0.1:8765';
  String? _token;
  final List<String> recordedCalls = [];

  SortField? lastSortField;
  SortDirection? lastSortDirection;
  EntryFilterType? lastFilterType;
  bool lastIncludeHidden = false;

  @override
  String get baseUrl => _baseUrl;

  @override
  String? get authToken => _token;

  @override
  void configureBackend({required String baseUrl, String? authToken}) {
    _baseUrl = baseUrl;
    _token = authToken;
  }

  @override
  Future<BackendHealth> checkHealth() async => const BackendHealth(
        status: 'ok',
        root: '/root',
        platform: 'Test',
        allowAllDrives: false,
        authRequired: false,
      );

  @override
  Future<List<RootLocation>> getRoots() async => const [
        RootLocation(label: 'Root', path: '/root', kind: 'root'),
      ];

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
  }) async {
    final resolved = path ?? '/root';
    recordedCalls.add('list:$resolved');
    lastSortField = sortField;
    lastSortDirection = sortDirection;
    lastFilterType = filterType;
    lastIncludeHidden = includeHidden;

    final now = DateTime.utc(2026, 12, 25);
    return DirectoryListing(
      currentPath: resolved,
      parentPath: resolved == '/root' ? null : '/root',
      rootPath: '/root',
      breadcrumbs: [BreadcrumbItem(label: 'root', path: '/root')],
      entries: [
        FsEntry(
          name: 'Docs',
          path: '$resolved/Docs',
          relativePath: 'Docs',
          parentPath: resolved,
          isDirectory: true,
          isSymlink: false,
          isHidden: false,
          size: 0,
          modifiedAt: now,
          createdAt: now,
          extension: '',
          category: 'folder',
        ),
      ],
      totalCount: 1,
      unfilteredCount: 1,
      truncated: false,
      recursive: recursive,
    );
  }

  @override
  String rawFileUrl(String path, {bool download = false}) =>
      '$_baseUrl/api/raw?path=$path';

  @override
  Future<EntryDetails> getEntryDetails(String path) async {
    final now = DateTime.utc(2026, 12, 25);
    return EntryDetails(
      entry: FsEntry(
        name: 'Docs',
        path: path,
        relativePath: 'Docs',
        parentPath: '/root',
        isDirectory: true,
        isSymlink: false,
        isHidden: false,
        size: 0,
        modifiedAt: now,
        createdAt: now,
        extension: '',
        category: 'folder',
      ),
      folderCount: 0,
      fileCount: 2,
      totalSize: 1024,
    );
  }

  @override
  Future<FilePreview> getFilePreview(String path) async => FilePreview(
        path: path,
        name: 'sample.txt',
        kind: 'text',
        mimeType: 'text/plain',
        size: 5,
        isBinary: false,
        truncated: false,
        lineCount: 1,
        content: 'hello',
      );

  @override
  Future<List<FsEntry>> copyEntries({
    required List<String> sources,
    String? destination,
  }) async {
    recordedCalls.add('copy:${sources.join(",")}');
    final now = DateTime.utc(2026, 12, 25);
    return [
      FsEntry(
        name: 'sample - Copy.txt',
        path: '/root/sample - Copy.txt',
        relativePath: 'sample - Copy.txt',
        parentPath: '/root',
        isDirectory: false,
        isSymlink: false,
        isHidden: false,
        size: 5,
        modifiedAt: now,
        createdAt: now,
        extension: '.txt',
        category: 'documents',
      ),
    ];
  }

  @override
  Future<DirectoryNode> getDirectoryTree({String? path, int depth = 2}) async {
    return const DirectoryNode(name: 'root', path: '/root', children: []);
  }

  @override
  Future<FsEntry> createFolder({
    required String parentPath,
    required String name,
  }) async {
    recordedCalls.add('mkdir:$parentPath/$name');
    final now = DateTime.utc(2026, 12, 25);
    return FsEntry(
      name: name,
      path: '$parentPath/$name',
      relativePath: name,
      parentPath: parentPath,
      isDirectory: true,
      isSymlink: false,
      isHidden: false,
      size: 0,
      modifiedAt: now,
      createdAt: now,
      extension: '',
      category: 'folder',
    );
  }

  @override
  Future<FsEntry> createFile({
    required String parentPath,
    required String name,
    String content = '',
  }) async {
    recordedCalls.add('file:$parentPath/$name');
    final now = DateTime.utc(2026, 12, 25);
    return FsEntry(
      name: name,
      path: '$parentPath/$name',
      relativePath: name,
      parentPath: parentPath,
      isDirectory: false,
      isSymlink: false,
      isHidden: false,
      size: content.length,
      modifiedAt: now,
      createdAt: now,
      extension: '',
      category: 'other',
    );
  }

  @override
  Future<FsEntry> renameEntry({
    required String path,
    required String newName,
  }) async {
    recordedCalls.add('rename:$path->$newName');
    final now = DateTime.utc(2026, 12, 25);
    return FsEntry(
      name: newName,
      path: '/root/$newName',
      relativePath: newName,
      parentPath: '/root',
      isDirectory: false,
      isSymlink: false,
      isHidden: false,
      size: 0,
      modifiedAt: now,
      createdAt: now,
      extension: '',
      category: 'other',
    );
  }

  @override
  Future<List<FsEntry>> moveEntries({
    required List<String> sources,
    required String destination,
  }) async {
    recordedCalls.add('move:${sources.join(",")}->$destination');
    return const [];
  }

  @override
  Future<int> deleteEntries({
    required List<String> paths,
    bool recursive = true,
  }) async {
    recordedCalls.add('delete:${paths.join(",")}');
    return paths.length;
  }

  @override
  void dispose() {}
}

void main() {
  test('initializes, navigates history, sorts, and filters', () async {
    final repo = _FakeRepository();
    final vm = FileExplorerViewModel(repository: repo);

    await vm.initialize();
    expect(vm.currentPath, '/root');
    expect(vm.canGoBack, isFalse);

    await vm.navigateTo('/root/Docs');
    expect(vm.currentPath, '/root/Docs');
    expect(vm.canGoBack, isTrue);

    await vm.goBack();
    expect(vm.currentPath, '/root');
    expect(vm.canGoForward, isTrue);

    await vm.goForward();
    expect(vm.currentPath, '/root/Docs');

    await vm.setSort(SortField.size);
    expect(repo.lastSortField, SortField.size);
    expect(repo.lastSortDirection, SortDirection.asc);

    await vm.setSort(SortField.size);
    expect(repo.lastSortDirection, SortDirection.desc);

    await vm.setFilterType(EntryFilterType.code);
    expect(repo.lastFilterType, EntryFilterType.code);

    await vm.setIncludeHidden(true);
    expect(repo.lastIncludeHidden, isTrue);

    await vm.createFolder('NewSub');
    expect(repo.recordedCalls, contains('mkdir:/root/Docs/NewSub'));

    vm.dispose();
  });
}

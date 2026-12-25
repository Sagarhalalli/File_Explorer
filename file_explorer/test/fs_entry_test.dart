import 'package:file_explorer/domain/models/directory_listing.dart';
import 'package:file_explorer/domain/models/fs_entry.dart';
import 'package:file_explorer/ui/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FsEntry JSON serialization', () {
    test('round-trips JSON cleanly', () {
      final original = FsEntry(
        name: 'notes.md',
        path: r'C:\Users\Demo\Documents\notes.md',
        relativePath: 'Documents/notes.md',
        parentPath: r'C:\Users\Demo\Documents',
        isDirectory: false,
        isSymlink: false,
        isHidden: false,
        size: 2048,
        modifiedAt: DateTime.utc(2026, 12, 25, 9, 30),
        createdAt: DateTime.utc(2026, 12, 20, 8, 0),
        extension: '.md',
        category: 'documents',
        mimeType: 'text/markdown',
      );

      final parsed = FsEntry.fromJson(original.toJson());
      expect(parsed.name, original.name);
      expect(parsed.path, original.path);
      expect(parsed.size, 2048);
      expect(parsed.extension, '.md');
      expect(parsed.category, 'documents');
      expect(parsed.modifiedAt, original.modifiedAt);
    });
  });

  group('DirectoryListing totals', () {
    test('computes folder, file, and byte counts', () {
      final listing = DirectoryListing.fromJson({
        'currentPath': r'C:\Demo',
        'parentPath': null,
        'rootPath': r'C:\Demo',
        'breadcrumbs': [
          {'label': 'Demo', 'path': r'C:\Demo'},
        ],
        'entries': [
          {
            'name': 'Docs',
            'path': r'C:\Demo\Docs',
            'isDirectory': true,
            'size': 0,
          },
          {
            'name': 'a.txt',
            'path': r'C:\Demo\a.txt',
            'isDirectory': false,
            'size': 512,
          },
          {
            'name': 'b.txt',
            'path': r'C:\Demo\b.txt',
            'isDirectory': false,
            'size': 1536,
          },
        ],
        'totalCount': 3,
        'unfilteredCount': 3,
        'truncated': false,
        'recursive': false,
      });

      expect(listing.folderCount, 1);
      expect(listing.fileCount, 2);
      expect(listing.totalFileBytes, 2048);
    });
  });

  group('formatters', () {
    test('formats byte sizes', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(1024), '1.00 KB');
      expect(formatBytes(1024 * 1024 * 5), '5.00 MB');
    });

    test('validates filenames', () {
      expect(validateFileName('report.pdf'), isNull);
      expect(validateFileName(''), isNotNull);
      expect(validateFileName('..'), isNotNull);
      expect(validateFileName('bad/name'), isNotNull);
      expect(validateFileName('trailing.'), isNotNull);
    });
  });
}

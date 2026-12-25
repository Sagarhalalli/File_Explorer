import 'fs_entry.dart';

/// Immutable snapshot of a directory listing returned by the backend.
class DirectoryListing {
  const DirectoryListing({
    required this.currentPath,
    required this.parentPath,
    required this.rootPath,
    required this.breadcrumbs,
    required this.entries,
    required this.totalCount,
    required this.unfilteredCount,
    required this.truncated,
    required this.recursive,
  });

  final String currentPath;
  final String? parentPath;
  final String rootPath;
  final List<BreadcrumbItem> breadcrumbs;
  final List<FsEntry> entries;
  final int totalCount;
  final int unfilteredCount;
  final bool truncated;
  final bool recursive;

  int get folderCount => entries.where((e) => e.isDirectory).length;
  int get fileCount => entries.where((e) => !e.isDirectory).length;
  int get totalFileBytes => entries
      .where((e) => !e.isDirectory)
      .fold<int>(0, (sum, entry) => sum + entry.size);

  factory DirectoryListing.fromJson(Map<String, dynamic> json) {
    final rawBreadcrumbs = json['breadcrumbs'] as List<dynamic>? ?? const [];
    final rawEntries = json['entries'] as List<dynamic>? ?? const [];

    return DirectoryListing(
      currentPath: json['currentPath'] as String? ?? '',
      parentPath: json['parentPath'] as String?,
      rootPath: json['rootPath'] as String? ?? '',
      breadcrumbs: rawBreadcrumbs
          .whereType<Map<String, dynamic>>()
          .map(BreadcrumbItem.fromJson)
          .toList(growable: false),
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(FsEntry.fromJson)
          .toList(growable: false),
      totalCount: (json['totalCount'] as num?)?.toInt() ?? rawEntries.length,
      unfilteredCount:
          (json['unfilteredCount'] as num?)?.toInt() ?? rawEntries.length,
      truncated: json['truncated'] as bool? ?? false,
      recursive: json['recursive'] as bool? ?? false,
    );
  }
}

/// Backend health metadata.
class BackendHealth {
  const BackendHealth({
    required this.status,
    required this.root,
    required this.platform,
    required this.allowAllDrives,
    required this.authRequired,
    this.version = '1.0.0',
    this.disk,
  });

  final String status;
  final String version;
  final String root;
  final String platform;
  final bool allowAllDrives;
  final bool authRequired;
  final DiskUsage? disk;

  factory BackendHealth.fromJson(Map<String, dynamic> json) {
    final rawDisk = json['disk'];
    return BackendHealth(
      status: json['status'] as String? ?? 'unknown',
      version: json['version'] as String? ?? '1.0.0',
      root: json['root'] as String? ?? '',
      platform: json['platform'] as String? ?? '',
      allowAllDrives: json['allowAllDrives'] as bool? ?? false,
      authRequired: json['authRequired'] as bool? ?? false,
      disk: rawDisk is Map<String, dynamic> ? DiskUsage.fromJson(rawDisk) : null,
    );
  }
}

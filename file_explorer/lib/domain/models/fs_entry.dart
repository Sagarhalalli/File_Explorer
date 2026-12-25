/// Immutable domain model representing a local file or folder.
class FsEntry {
  const FsEntry({
    required this.name,
    required this.path,
    required this.relativePath,
    required this.parentPath,
    required this.isDirectory,
    required this.isSymlink,
    required this.isHidden,
    required this.size,
    required this.modifiedAt,
    required this.createdAt,
    required this.extension,
    required this.category,
    this.mimeType,
    this.childCount,
  });

  final String name;
  final String path;
  final String relativePath;
  final String parentPath;
  final bool isDirectory;
  final bool isSymlink;
  final bool isHidden;
  final int size;
  final DateTime modifiedAt;
  final DateTime createdAt;
  final String extension;
  final String category;
  final String? mimeType;
  final int? childCount;

  factory FsEntry.fromJson(Map<String, dynamic> json) {
    final rawModified = json['modifiedAt'] as String?;
    final rawCreated = json['createdAt'] as String?;
    return FsEntry(
      name: json['name'] as String? ?? '',
      path: json['path'] as String? ?? '',
      relativePath: json['relativePath'] as String? ?? '',
      parentPath: json['parentPath'] as String? ?? '',
      isDirectory: json['isDirectory'] as bool? ?? false,
      isSymlink: json['isSymlink'] as bool? ?? false,
      isHidden: json['isHidden'] as bool? ?? false,
      size: (json['size'] as num?)?.toInt() ?? 0,
      modifiedAt: rawModified != null
          ? DateTime.tryParse(rawModified) ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      createdAt: rawCreated != null
          ? DateTime.tryParse(rawCreated) ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      extension: json['extension'] as String? ?? '',
      category: json['category'] as String? ?? 'other',
      mimeType: json['mimeType'] as String?,
      childCount: (json['childCount'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'path': path,
        'relativePath': relativePath,
        'parentPath': parentPath,
        'isDirectory': isDirectory,
        'isSymlink': isSymlink,
        'isHidden': isHidden,
        'size': size,
        'modifiedAt': modifiedAt.toUtc().toIso8601String(),
        'createdAt': createdAt.toUtc().toIso8601String(),
        'extension': extension,
        'category': category,
        'mimeType': mimeType,
        'childCount': childCount,
      };
}

/// A clickable breadcrumb segment in the path navigation bar.
class BreadcrumbItem {
  const BreadcrumbItem({
    required this.label,
    required this.path,
  });

  final String label;
  final String path;

  factory BreadcrumbItem.fromJson(Map<String, dynamic> json) {
    return BreadcrumbItem(
      label: json['label'] as String? ?? '',
      path: json['path'] as String? ?? '',
    );
  }
}

/// Disk usage snapshot in bytes reported by the local backend.
class DiskUsage {
  const DiskUsage({
    required this.total,
    required this.used,
    required this.free,
  });

  final int total;
  final int used;
  final int free;

  double get usedRatio => total <= 0 ? 0 : (used / total).clamp(0.0, 1.0);

  factory DiskUsage.fromJson(Map<String, dynamic> json) {
    return DiskUsage(
      total: (json['total'] as num?)?.toInt() ?? 0,
      used: (json['used'] as num?)?.toInt() ?? 0,
      free: (json['free'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Preview payload returned by `/api/preview`.
class FilePreview {
  const FilePreview({
    required this.path,
    required this.name,
    required this.kind,
    required this.mimeType,
    required this.size,
    required this.isBinary,
    required this.truncated,
    required this.lineCount,
    this.content,
  });

  final String path;
  final String name;
  final String kind; // 'text', 'image', or 'binary'
  final String mimeType;
  final int size;
  final bool isBinary;
  final bool truncated;
  final int lineCount;
  final String? content;

  factory FilePreview.fromJson(Map<String, dynamic> json) {
    return FilePreview(
      path: json['path'] as String? ?? '',
      name: json['name'] as String? ?? '',
      kind: json['kind'] as String? ?? 'binary',
      mimeType: json['mimeType'] as String? ?? 'application/octet-stream',
      size: (json['size'] as num?)?.toInt() ?? 0,
      isBinary: json['isBinary'] as bool? ?? false,
      truncated: json['truncated'] as bool? ?? false,
      lineCount: (json['lineCount'] as num?)?.toInt() ?? 0,
      content: json['content'] as String?,
    );
  }
}

/// Detailed metadata returned by `/api/info`.
class EntryDetails {
  const EntryDetails({
    required this.entry,
    this.childCount,
    this.folderCount,
    this.fileCount,
    this.totalSize,
    this.sizeTruncated = false,
  });

  final FsEntry entry;
  final int? childCount;
  final int? folderCount;
  final int? fileCount;
  final int? totalSize;
  final bool sizeTruncated;

  factory EntryDetails.fromJson(Map<String, dynamic> json) {
    return EntryDetails(
      entry: FsEntry.fromJson(json),
      childCount: (json['childCount'] as num?)?.toInt(),
      folderCount: (json['folderCount'] as num?)?.toInt(),
      fileCount: (json['fileCount'] as num?)?.toInt(),
      totalSize: (json['totalSize'] as num?)?.toInt(),
      sizeTruncated: json['sizeTruncated'] as bool? ?? false,
    );
  }
}

/// A sidebar shortcut location exposed by the backend.
class RootLocation {
  const RootLocation({
    required this.label,
    required this.path,
    required this.kind,
    this.disk,
  });

  final String label;
  final String path;
  final String kind;
  final DiskUsage? disk;

  factory RootLocation.fromJson(Map<String, dynamic> json) {
    final rawDisk = json['disk'];
    return RootLocation(
      label: json['label'] as String? ?? '',
      path: json['path'] as String? ?? '',
      kind: json['kind'] as String? ?? 'root',
      disk: rawDisk is Map<String, dynamic> ? DiskUsage.fromJson(rawDisk) : null,
    );
  }
}

/// Lightweight recursive directory node for the move-destination picker.
class DirectoryNode {
  const DirectoryNode({
    required this.name,
    required this.path,
    required this.children,
  });

  final String name;
  final String path;
  final List<DirectoryNode> children;

  factory DirectoryNode.fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'] as List<dynamic>? ?? const [];
    return DirectoryNode(
      name: json['name'] as String? ?? '',
      path: json['path'] as String? ?? '',
      children: rawChildren
          .whereType<Map<String, dynamic>>()
          .map(DirectoryNode.fromJson)
          .toList(growable: false),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../domain/models/fs_entry.dart';

/// Formats raw byte counts into compact human-readable strings.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unitIndex = -1;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  final decimals = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
  return '${value.toStringAsFixed(decimals)} ${units[unitIndex]}';
}

/// Formats a [DateTime] into a compact local timestamp (`YYYY-MM-DD HH:MM`).
String formatTimestamp(DateTime dateTime) {
  final local = dateTime.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Returns an appropriate Material icon for a filesystem entry.
IconData entryIcon(FsEntry entry) {
  if (entry.isDirectory) {
    return entry.isHidden ? Icons.folder_outlined : Icons.folder_rounded;
  }
  return switch (entry.category) {
    'images' => Icons.image_outlined,
    'documents' => switch (p.extension(entry.name).toLowerCase()) {
        '.pdf' => Icons.picture_as_pdf_outlined,
        '.xls' || '.xlsx' || '.csv' || '.ods' => Icons.table_chart_outlined,
        _ => Icons.description_outlined,
      },
    'code' => Icons.code_rounded,
    'media' => switch (p.extension(entry.name).toLowerCase()) {
        '.mp3' || '.wav' || '.flac' || '.aac' || '.ogg' || '.m4a' =>
          Icons.audio_file_outlined,
        _ => Icons.video_file_outlined,
      },
    'archives' => Icons.folder_zip_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

/// Returns a subtle accent color for an entry category.
Color entryColor(FsEntry entry, ColorScheme scheme) {
  if (entry.isDirectory) {
    return const Color(0xFFD97706); // Warm amber folder icon
  }
  return switch (entry.category) {
    'images' => const Color(0xFF059669),
    'documents' => const Color(0xFF2563EB),
    'code' => const Color(0xFF7C3AED),
    'media' => const Color(0xFFDB2777),
    'archives' => const Color(0xFF475569),
    _ => scheme.onSurfaceVariant,
  };
}

/// Maps a sidebar shortcut location kind to an icon.
IconData rootLocationIcon(String kind) => switch (kind) {
      'home' => Icons.home_outlined,
      'desktop' => Icons.desktop_windows_outlined,
      'documents' => Icons.description_outlined,
      'downloads' => Icons.download_outlined,
      'pictures' => Icons.photo_library_outlined,
      'drive' => Icons.storage_outlined,
      _ => Icons.folder_special_outlined,
    };

/// Client-side filename validation matching the backend rules.
String? validateFileName(String? raw) {
  final name = (raw ?? '').trim();
  if (name.isEmpty) return 'Name is required.';
  if (name == '.' || name == '..') return 'Name cannot be "." or "..".';
  if (RegExp(r'[<>:"/\\|?*\x00-\x1F]').hasMatch(name)) {
    return 'Cannot contain < > : " / \\ | ? *';
  }
  if (name.endsWith(' ') || name.endsWith('.')) {
    return 'Cannot end with a space or period.';
  }
  return null;
}

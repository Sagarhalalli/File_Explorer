import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../../../domain/models/explorer_options.dart';
import '../../../../../domain/models/fs_entry.dart';
import '../../../../core/utils/formatters.dart';
import '../../view_models/file_explorer_view_model.dart';

/// Left navigation sidebar with quick locations, smart category filters,
/// live disk storage bar, and backend connection status.
class ExplorerSidebar extends StatelessWidget {
  const ExplorerSidebar({
    super.key,
    required this.viewModel,
    required this.onOpenSettings,
    this.onLocationSelected,
  });

  final FileExplorerViewModel viewModel;
  final VoidCallback onOpenSettings;
  final VoidCallback? onLocationSelected;

  static const _quickFilters = <(EntryFilterType, IconData, Color)>[
    (EntryFilterType.images, Icons.image_outlined, Color(0xFF059669)),
    (EntryFilterType.documents, Icons.description_outlined, Color(0xFF2563EB)),
    (EntryFilterType.code, Icons.code_rounded, Color(0xFF7C3AED)),
    (EntryFilterType.media, Icons.perm_media_outlined, Color(0xFFDB2777)),
    (EntryFilterType.archives, Icons.folder_zip_outlined, Color(0xFF475569)),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isDark = scheme.brightness == Brightness.dark;
    final roots = viewModel.roots;
    final health = viewModel.health;
    final isConnected = health != null && viewModel.errorMessage == null;
    final disk = health?.disk;

    return Container(
      width: 248,
      color: isDark
          ? scheme.surfaceContainerLowest
          : scheme.surfaceContainerLow.withValues(alpha: 0.75),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 14, 14),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [scheme.primary, scheme.tertiary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.folder_copy_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'File Explorer',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        isConnected ? 'Local API v${health.version}' : 'Offline',
                        style: textTheme.labelSmall?.copyWith(
                          color: isConnected
                              ? const Color(0xFF10B981)
                              : scheme.error,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                  child: Text(
                    'LOCATIONS',
                    style: textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.9,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (roots.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      'Connect to the local backend to browse locations.',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (final RootLocation location in roots)
                    _SidebarNavTile(
                      label: location.label,
                      icon: rootLocationIcon(location.kind),
                      isSelected: viewModel.currentPath.isNotEmpty &&
                          p.equals(viewModel.currentPath, location.path),
                      onTap: () {
                        viewModel.navigateTo(location.path);
                        onLocationSelected?.call();
                      },
                    ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                  child: Text(
                    'QUICK FILTERS',
                    style: textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.9,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final (type, icon, color) in _quickFilters)
                  _SidebarNavTile(
                    label: type.label,
                    icon: icon,
                    accentColor: color,
                    isSelected: viewModel.filterType == type,
                    onTap: () {
                      viewModel.setFilterType(
                        viewModel.filterType == type
                            ? EntryFilterType.all
                            : type,
                      );
                      onLocationSelected?.call();
                    },
                  ),
              ],
            ),
          ),
          if (disk != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Storage',
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${(disk.usedRatio * 100).round()}% used',
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: disk.usedRatio,
                        minHeight: 6,
                        backgroundColor:
                            scheme.outlineVariant.withValues(alpha: 0.45),
                        color: disk.usedRatio > 0.88
                            ? scheme.error
                            : scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${formatBytes(disk.free)} free of ${formatBytes(disk.total)}',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isConnected
                        ? const Color(0xFF10B981)
                        : scheme.error,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isConnected
                        ? (health.platform.isNotEmpty
                            ? 'Connected · ${health.platform}'
                            : 'Connected')
                        : 'Backend Offline',
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Backend settings',
                  iconSize: 18,
                  visualDensity: VisualDensity.compact,
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.tune_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavTile extends StatelessWidget {
  const _SidebarNavTile({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
    this.accentColor,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconColor = isSelected
        ? scheme.primary
        : (accentColor ?? scheme.onSurfaceVariant);

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: isSelected
            ? scheme.primaryContainer.withValues(alpha: 0.6)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected ? scheme.primary : scheme.onSurface,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

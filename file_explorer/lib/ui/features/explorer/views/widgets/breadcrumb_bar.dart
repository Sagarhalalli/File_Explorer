import 'package:flutter/material.dart';

import '../../view_models/file_explorer_view_model.dart';

/// Navigation controls and clickable breadcrumb / editable path input bar.
class BreadcrumbBar extends StatefulWidget {
  const BreadcrumbBar({
    super.key,
    required this.viewModel,
  });

  final FileExplorerViewModel viewModel;

  @override
  State<BreadcrumbBar> createState() => _BreadcrumbBarState();
}

class _BreadcrumbBarState extends State<BreadcrumbBar> {
  bool _isEditingPath = false;
  late final TextEditingController _pathController;
  late final FocusNode _pathFocusNode;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController();
    _pathFocusNode = FocusNode()
      ..addListener(() {
        if (!_pathFocusNode.hasFocus && _isEditingPath) {
          setState(() => _isEditingPath = false);
        }
      });
  }

  @override
  void dispose() {
    _pathController.dispose();
    _pathFocusNode.dispose();
    super.dispose();
  }

  void _startEditing() {
    _pathController.text = widget.viewModel.currentPath;
    _pathController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _pathController.text.length,
    );
    setState(() => _isEditingPath = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pathFocusNode.requestFocus();
    });
  }

  void _submitPath() {
    final target = _pathController.text.trim();
    setState(() => _isEditingPath = false);
    if (target.isNotEmpty) {
      widget.viewModel.navigateTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final scheme = Theme.of(context).colorScheme;
    final crumbs = vm.breadcrumbs;

    return Row(
      children: [
        IconButton(
          tooltip: 'Back',
          visualDensity: VisualDensity.compact,
          onPressed: vm.canGoBack ? vm.goBack : null,
          icon: const Icon(Icons.arrow_back_rounded, size: 19),
        ),
        IconButton(
          tooltip: 'Forward',
          visualDensity: VisualDensity.compact,
          onPressed: vm.canGoForward ? vm.goForward : null,
          icon: const Icon(Icons.arrow_forward_rounded, size: 19),
        ),
        IconButton(
          tooltip: 'Up one folder',
          visualDensity: VisualDensity.compact,
          onPressed: vm.canGoUp ? vm.goUp : null,
          icon: const Icon(Icons.arrow_upward_rounded, size: 19),
        ),
        IconButton(
          tooltip: 'Refresh',
          visualDensity: VisualDensity.compact,
          onPressed: vm.refresh,
          icon: const Icon(Icons.refresh_rounded, size: 19),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _isEditingPath
              ? TextField(
                  controller: _pathController,
                  focusNode: _pathFocusNode,
                  onSubmitted: (_) => _submitPath(),
                  decoration: InputDecoration(
                    hintText: 'Enter absolute directory path...',
                    prefixIcon: const Icon(Icons.folder_open_rounded, size: 18),
                    suffixIcon: IconButton(
                      tooltip: 'Go',
                      icon: const Icon(Icons.keyboard_return_rounded, size: 18),
                      onPressed: _submitPath,
                    ),
                  ),
                )
              : InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _startEditing,
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color:
                          scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.folder_open_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: crumbs.isEmpty
                              ? Text(
                                  vm.currentPath.isEmpty
                                      ? 'No directory loaded'
                                      : vm.currentPath,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                )
                              : ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: crumbs.length,
                                  separatorBuilder: (_, __) => Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  itemBuilder: (context, index) {
                                    final crumb = crumbs[index];
                                    final isLast = index == crumbs.length - 1;
                                    return Center(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: isLast
                                            ? null
                                            : () => vm.navigateTo(crumb.path),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            crumb.label,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: isLast
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                              color: isLast
                                                  ? scheme.onSurface
                                                  : scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                        Tooltip(
                          message: 'Edit path',
                          child: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

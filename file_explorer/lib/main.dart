import 'package:flutter/material.dart';

import 'data/repositories/file_explorer_repository.dart';
import 'data/services/file_explorer_api_service.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/features/explorer/view_models/file_explorer_view_model.dart';
import 'ui/features/explorer/views/file_explorer_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FileExplorerApp());
}

class FileExplorerApp extends StatefulWidget {
  const FileExplorerApp({super.key});

  @override
  State<FileExplorerApp> createState() => _FileExplorerAppState();
}

class _FileExplorerAppState extends State<FileExplorerApp> {
  late final FileExplorerViewModel _viewModel;
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    final apiService = FileExplorerApiService(
      baseUrl: const String.fromEnvironment(
        'EXPLORER_API_URL',
        defaultValue: FileExplorerApiService.defaultBaseUrl,
      ),
    );
    final repository = LocalApiFileExplorerRepository(apiService: apiService);
    _viewModel = FileExplorerViewModel(repository: repository);
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = switch (_themeMode) {
        ThemeMode.dark => ThemeMode.light,
        ThemeMode.light => ThemeMode.dark,
        ThemeMode.system => ThemeMode.dark,
      };
    });
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'File Explorer',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      home: FileExplorerPage(
        viewModel: _viewModel,
        themeMode: _themeMode,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

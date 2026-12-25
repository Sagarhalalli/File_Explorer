import 'package:flutter/material.dart';

/// Connection configuration returned by [BackendSettingsDialog].
class BackendSettingsResult {
  const BackendSettingsResult({
    required this.baseUrl,
    this.authToken,
  });

  final String baseUrl;
  final String? authToken;
}

/// Dialog for updating the local backend REST API URL and optional bearer token.
class BackendSettingsDialog extends StatefulWidget {
  const BackendSettingsDialog({
    super.key,
    required this.initialUrl,
    this.initialToken,
  });

  final String initialUrl;
  final String? initialToken;

  @override
  State<BackendSettingsDialog> createState() => _BackendSettingsDialogState();
}

class _BackendSettingsDialogState extends State<BackendSettingsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.initialUrl);
    _tokenController = TextEditingController(text: widget.initialToken ?? '');
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final token = _tokenController.text.trim();
    Navigator.of(context).pop(
      BackendSettingsResult(
        baseUrl: _urlController.text.trim(),
        authToken: token.isEmpty ? null : token,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Backend API Settings'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _urlController,
                decoration: const InputDecoration(
                  labelText: 'Server URL',
                  hintText: 'http://127.0.0.1:8765',
                ),
                validator: (value) {
                  final raw = (value ?? '').trim();
                  final uri = Uri.tryParse(raw);
                  if (uri == null ||
                      !uri.hasScheme ||
                      (uri.scheme != 'http' && uri.scheme != 'https') ||
                      uri.host.isEmpty) {
                    return 'Enter a valid http:// or https:// URL.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _tokenController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Bearer Token (optional)',
                  hintText: 'Only needed if backend uses --token',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Save & Connect'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';

/// Result returned from [CreateRenameDialog].
class CreateRenameResult {
  const CreateRenameResult({required this.name, this.content = ''});
  final String name;
  final String content;
}

/// Reusable dialog for creating folders, creating files, or renaming entries.
class CreateRenameDialog extends StatefulWidget {
  const CreateRenameDialog({
    super.key,
    required this.title,
    required this.label,
    required this.confirmLabel,
    this.initialName = '',
    this.showContentField = false,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final String initialName;
  final bool showContentField;

  @override
  State<CreateRenameDialog> createState() => _CreateRenameDialogState();
}

class _CreateRenameDialogState extends State<CreateRenameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _contentController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _contentController = TextEditingController();
    if (widget.initialName.isNotEmpty) {
      final dotIndex = widget.initialName.lastIndexOf('.');
      final extent = dotIndex > 0 ? dotIndex : widget.initialName.length;
      _nameController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: extent,
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      CreateRenameResult(
        name: _nameController.text.trim(),
        content: _contentController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                autofocus: true,
                validator: validateFileName,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: widget.label,
                  hintText: widget.showContentField
                      ? 'example.txt'
                      : 'My Folder',
                ),
              ),
              if (widget.showContentField) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _contentController,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Initial content (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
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
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

import 'package:file_explorer/ui/features/explorer/views/widgets/create_rename_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CreateRenameDialog validates empty folder names',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CreateRenameDialog(
            title: 'New Folder',
            label: 'Folder name',
            confirmLabel: 'Create',
          ),
        ),
      ),
    );

    expect(find.text('New Folder'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(find.text('Name is required.'), findsOneWidget);
  });
}

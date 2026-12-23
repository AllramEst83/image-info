import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../recents/recents_store.dart';
import 'screens/details_screen.dart';

/// Lets the user pick a file and shows it. With [replace] it takes the place of the open image.
Future<void> pickImage(BuildContext context, WidgetRef ref, {bool replace = false}) async {
  final f = await FilePicker.pickFile();
  if (f == null || f.path == null || !context.mounted) return;
  ref.read(recentsProvider.notifier).add(f.path!, f.name, File(f.path!).lengthSync());
  final route = MaterialPageRoute<void>(builder: (_) => DetailsScreen(path: f.path!, name: f.name));
  final nav = Navigator.of(context);
  replace ? nav.pushReplacement(route) : nav.push(route);
}

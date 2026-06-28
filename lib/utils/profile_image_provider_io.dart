import 'dart:io';

import 'package:flutter/widgets.dart';

ImageProvider? localProfileImageProvider(String path) {
  final trimmedPath = path.trim();
  if (trimmedPath.isEmpty) {
    return null;
  }

  final file = File(trimmedPath);
  if (!file.existsSync()) {
    return null;
  }

  return FileImage(file);
}

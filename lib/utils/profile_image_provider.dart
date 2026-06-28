import 'package:flutter/widgets.dart';

import 'profile_image_provider_stub.dart'
    if (dart.library.io) 'profile_image_provider_io.dart';

ImageProvider? buildProfileImageProvider({
  required String localPath,
  required String networkUrl,
}) {
  final localImageProvider = localProfileImageProvider(localPath);
  if (localImageProvider != null) {
    return localImageProvider;
  }

  final trimmedNetworkUrl = networkUrl.trim();
  if (trimmedNetworkUrl.isEmpty) {
    return null;
  }

  return NetworkImage(trimmedNetworkUrl);
}

import 'package:flutter/services.dart';

import 'link_config.dart';

/// HTTPS URLs carry only the catalog's stable path, never an arbitrary audio URL.
class LectureLinks {
  static const channel = MethodChannel('com.shravanam.app/links');

  static Uri forPath(String path) => Uri.https(
        kLinkHost,
        '/listen',
        {'path': path},
      );

  static String? parse(String value) {
    try {
      return _parse(value);
    } on FormatException {
      return null;
    }
  }

  static String? _parse(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.userInfo.isNotEmpty || uri.hasFragment) return null;
    final web = uri.scheme == 'https' && uri.host == kLinkHost &&
        uri.port == 443 && uri.path == '/listen';
    final app = uri.scheme == 'shravanam' && uri.host == 'listen' &&
        uri.path.isEmpty && !uri.hasPort;
    if (!web && !app) return null;
    final paths = uri.queryParametersAll['path'];
    if (paths == null || paths.length != 1) return null;
    final path = paths.single;
    if (!path.startsWith('/') || path.startsWith('//') ||
        path.contains('\\') || path.contains(RegExp(r'[\x00-\x1f]')) ||
        path.split('/').any((part) => part == '.' || part == '..') ||
        !path.toLowerCase().endsWith('.mp3')) {
      return null;
    }
    return path;
  }

  static Future<void> share(String path, String title) async {
    if (kLinkHost.endsWith('.invalid')) {
      throw StateError('Audio sharing is not configured in this build.');
    }
    await channel.invokeMethod<void>('share', {
      'text': '$title\nListen on Shravanam\n${forPath(path)}',
    });
  }
}

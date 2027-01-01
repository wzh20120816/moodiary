import 'dart:convert';

import 'media_markup.dart';

/// Inline links that replaced an image or video shown as text.
final class MediaLink {
  static const scheme = 'moodiary://media/';

  static String? encode(MediaKind kind, Iterable<MediaLinkItem> items) {
    if (kind != MediaKind.image && kind != MediaKind.video) return null;
    final entries = [
      for (final item in items) {'src': item.src, 'name': item.name},
    ];
    if (entries.isEmpty) return null;
    final data = jsonEncode({'kind': kind.name, 'items': entries});
    return '$scheme${base64UrlEncode(utf8.encode(data))}';
  }

  static MediaLink? parse(String? href) {
    if (href == null || !href.startsWith(scheme)) return null;
    try {
      final data = jsonDecode(
        utf8.decode(base64Url.decode(href.substring(scheme.length))),
      );
      if (data is! Map) return null;
      final kind = switch (data['kind']) {
        'image' => MediaKind.image,
        'video' => MediaKind.video,
        _ => null,
      };
      final raw = data['items'];
      if (kind == null || raw is! List) return null;
      final items = <MediaLinkItem>[];
      for (final entry in raw) {
        if (entry is! Map) continue;
        final src = entry['src'];
        if (src is! String || src.isEmpty) continue;
        final name = entry['name'];
        items.add(MediaLinkItem(src: src, name: name is String ? name : ''));
      }
      return items.isEmpty ? null : MediaLink(kind, List.unmodifiable(items));
    } on FormatException {
      return null;
    }
  }

  MediaLink(this.kind, this.items);

  final MediaKind kind;
  final List<MediaLinkItem> items;

  String get href => MediaLink.encode(kind, items)!;
}

class MediaLinkItem {
  const MediaLinkItem({required this.src, required this.name});

  final String src;
  final String name;
}

part of 'editor_widget.dart';

MediaLink? _textMediaLink(ft.Node node) {
  if (node.type != 'image' && node.type != 'video') return null;
  if (node.attrs['displayMode'] != 'text') return null;
  final src = node.attrs['src'];
  if (src is! String || src.isEmpty) return null;
  final name = node.attrs['name'];
  return MediaLink(node.type == 'image' ? MediaKind.image : MediaKind.video, [
    MediaLinkItem(src: src, name: name is String ? name : ''),
  ]);
}

String _mediaLinkLabel(MediaKind kind, int count) {
  final t = l10n.editor.toolbar;
  final base = kind == MediaKind.image ? t.viewImage : t.viewVideo;
  return count > 1 ? '$base${t.mediaItemCount(count: count)}' : base;
}

ft.Node _mediaLinkText(
  ft.Schema schema,
  MediaLink link, {
  List<ft.Mark> keep = const [],
}) {
  final marks = schema.addMark([
    for (final mark in keep)
      if (mark.type != 'link') mark,
  ], schema.mark('link', {'href': link.href}));
  return schema.node(
    'text',
    text: _mediaLinkLabel(link.kind, link.items.length),
    marks: marks,
  );
}

({MediaLink link})? _textMediaLinkMark(ft.Node node) {
  if (!node.isText) return null;
  for (final mark in node.marks) {
    if (mark.type != 'link') continue;
    final href = mark.attrs['href'];
    final link = MediaLink.parse(href is String ? href : null);
    if (link != null) return (link: link);
  }
  return null;
}

bool _mediaLinkSeparator(ft.Node node) =>
    node.type == 'hardBreak' ||
    node.isText &&
        (node.text ?? '').trimRight().length < (node.text ?? '').length;

ft.Node _appendMediaLink(ft.Node paragraph, MediaLink link) {
  final children = [for (final child in paragraph.content) child];
  var last = children.length - 1;
  while (last >= 0 &&
      children[last].isText &&
      (children[last].text ?? '').trim().isEmpty) {
    last--;
  }
  if (last >= 0) {
    final child = children[last];
    final existing = _textMediaLinkMark(child);
    if (existing != null && existing.link.kind == link.kind) {
      final merged = MediaLink(link.kind, [
        ...existing.link.items,
        ...link.items,
      ]);
      children[last] = _mediaLinkText(
        paragraph.schema,
        merged,
        keep: child.marks,
      );
      return paragraph.copy(ft.Fragment(children));
    }
  }
  if (children.isNotEmpty && !_mediaLinkSeparator(children.last)) {
    children.add(paragraph.schema.node('text', text: ' '));
  }
  children.add(_mediaLinkText(paragraph.schema, link));
  return paragraph.copy(ft.Fragment(children));
}

ft.Node _normalizeMediaText(ft.Node doc) {
  ft.Node normalize(ft.Node node) {
    if (node.isTextblock || node.isLeaf || node.childCount == 0) return node;
    final out = <ft.Node>[];
    var changed = false;
    for (final child in node.content) {
      final link = _textMediaLink(child);
      if (link != null) {
        changed = true;
        final schema = child.schema;
        final paragraph =
            out.isNotEmpty &&
                out.last.isTextblock &&
                schema.nodes[out.last.type]?.code != true
            ? out.removeLast()
            : schema.node('paragraph');
        out.add(_appendMediaLink(paragraph, link));
      } else {
        final next = normalize(child);
        if (!identical(next, child)) changed = true;
        out.add(next);
      }
    }
    if (!changed) return node;
    return node.schema.node(node.type, attrs: node.attrs, content: out);
  }

  return normalize(doc);
}

_LoadedDocument _inlineMediaText(
  _LoadedDocument loaded, {
  String? contentText,
}) {
  if (loaded.error != null) return loaded;
  final doc = _normalizeMediaText(loaded.doc);
  if (identical(doc, loaded.doc)) return loaded;
  final imageNodes = <String, List<ft.Node>>{};
  return (
    doc: doc,
    error: null,
    metadata: _extractNodeMetadata(
      doc,
      contentText: contentText,
      imageNodes: imageNodes,
    ),
    imageNodes: imageNodes,
  );
}

extension _HostMediaText on MoodiaryEditorHost {
  bool _convertSelectedMediaText() {
    if (readOnly) return false;
    final selection = editor.state.selection;
    final node = editor.state.doc.nodeAt(selection.from);
    if (selection is! ft.NodeSelection ||
        node == null ||
        (node.type != 'image' && node.type != 'video')) {
      return false;
    }
    final tr = editor.state.tr
      ..step(ft.AttrStep(selection.from, 'displayMode', 'text'));
    final next = _normalizeMediaText(tr.doc);
    if (!identical(next, tr.doc)) {
      tr.replace(0, tr.doc.content.size, ft.Slice(next.content, 0, 0));
    }
    editor.apply(tr);
    return true;
  }
}

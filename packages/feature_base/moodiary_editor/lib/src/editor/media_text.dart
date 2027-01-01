part of 'editor_widget.dart';

/// The media link mark left behind by 2.20.0's text display mode, if any.
({MediaLink link})? _textMediaLink(ft.Node node) {
  if (!node.isText) return null;
  for (final mark in node.marks) {
    if (mark.type != 'link') continue;
    final href = mark.attrs['href'];
    final link = MediaLink.parse(href is String ? href : null);
    if (link != null) return (link: link);
  }
  return null;
}

bool _isRestorableMediaLink(MediaLink link) =>
    link.kind == MediaKind.image || link.kind == MediaKind.video;

void _trimTrailingSpace(List<ft.Node> nodes) {
  while (nodes.isNotEmpty) {
    final last = nodes.last;
    if (!last.isText) return;
    final text = last.text ?? '';
    final trimmed = text.replaceFirst(RegExp(r'\s+$'), '');
    if (trimmed == text) return;
    nodes.removeLast();
    if (trimmed.isNotEmpty) {
      nodes.add(last.schema.node('text', text: trimmed, marks: last.marks));
    }
  }
}

List<ft.Node> _mediaNodesFromLink(MediaLink link, ft.Schema schema) {
  final type = link.kind == MediaKind.image ? 'image' : 'video';
  return [
    for (final item in link.items)
      schema.node(
        type,
        attrs: {'src': item.src, 'name': item.name, 'displayMode': 'text'},
      ),
  ];
}

List<ft.Node> _restoreMediaTextblock(ft.Node node) {
  final out = <ft.Node>[];
  final pending = <ft.Node>[];
  var changed = false;

  void flush() {
    if (pending.isEmpty) return;
    _trimTrailingSpace(pending);
    if (pending.isNotEmpty) {
      out.add(node.copy(ft.Fragment([...pending])));
    }
    pending.clear();
  }

  for (final child in node.content) {
    final media = _textMediaLink(child);
    if (media == null || !_isRestorableMediaLink(media.link)) {
      pending.add(child);
      continue;
    }
    changed = true;
    flush();
    out.addAll(_mediaNodesFromLink(media.link, node.schema));
  }
  flush();
  return changed ? out : [node];
}

List<ft.Node> _restoreMediaTextNodes(ft.Node node) {
  if (node.isTextblock) return _restoreMediaTextblock(node);
  if (node.isLeaf || node.childCount == 0) return [node];
  final out = <ft.Node>[];
  var changed = false;
  for (final child in node.content) {
    final next = _restoreMediaTextNodes(child);
    if (next.length == 1 && identical(next.single, child)) {
      out.add(child);
    } else {
      changed = true;
      out.addAll(next);
    }
  }
  if (!changed) return [node];
  return [node.copy(ft.Fragment(out))];
}

/// Older builds stored the text display mode as inline links. Restore those
/// links to media nodes so the display mode stays switchable from the editor.
_LoadedDocument _restoreMediaText(
  _LoadedDocument loaded, {
  String? contentText,
}) {
  if (loaded.error != null) return loaded;
  final doc = _restoreMediaTextNodes(loaded.doc).single;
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

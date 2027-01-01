import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tiptap/flutter_tiptap.dart' as ft;
import 'package:moodiary_content/moodiary_content.dart';
import 'package:moodiary_editor/moodiary_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MoodiaryEditorHost host(String content) {
    final h = MoodiaryEditorHost(
      MoodiaryEditor(initialContent: content, readOnly: false),
    );
    addTearDown(h.dispose);
    return h;
  }

  String docJson(List<Map<String, Object?>> children) => jsonEncode({
    'type': 'doc',
    'attrs': {'v': 3},
    'content': children,
  });

  Map<String, Object?> paragraph(String text) => {
    'type': 'paragraph',
    'content': [
      if (text.isNotEmpty) {'type': 'text', 'text': text},
    ],
  };

  Map<String, Object?> media(
    String type,
    String src,
    String name, {
    String? displayMode,
  }) => {
    'type': type,
    'attrs': {'src': src, 'name': name, 'displayMode': displayMode},
  };

  Map<String, Object?> text(String value, {MediaLink? link}) => {
    'type': 'text',
    'text': value,
    if (link != null)
      'marks': [
        {
          'type': 'link',
          'attrs': {'href': link.href},
        },
      ],
  };

  MediaLink? mediaLinkOf(ft.Node node) {
    for (final mark in node.marks) {
      if (mark.type != 'link') continue;
      final href = mark.attrs['href'];
      final link = MediaLink.parse(href is String ? href : null);
      if (link != null) return link;
    }
    return null;
  }

  List<ft.Node> nodesOf(ft.Node doc, String type) {
    final nodes = <ft.Node>[];
    doc.descendants((node, position, parent, index) {
      if (node.type == type) nodes.add(node);
      return true;
    });
    return nodes;
  }

  List<ft.Node> mediaNodes(ft.Node doc) {
    final nodes = <ft.Node>[];
    doc.descendants((node, position, parent, index) {
      if (node.type == 'image' || node.type == 'video') nodes.add(node);
      return true;
    });
    return nodes;
  }

  List<ft.Node> mediaLinkNodes(ft.Node doc) {
    final nodes = <ft.Node>[];
    doc.descendants((node, position, parent, index) {
      if (mediaLinkOf(node) != null) nodes.add(node);
      return true;
    });
    return nodes;
  }

  test('legacy media links become media nodes again', () {
    final images = MediaLink(MediaKind.image, const [
      MediaLinkItem(src: 'image-1.png', name: 'one'),
      MediaLinkItem(src: 'image-2.png', name: 'two'),
    ]);
    final video = MediaLink(MediaKind.video, const [
      MediaLinkItem(src: 'video-1.mp4', name: 'clip'),
    ]);
    final h = host(
      docJson([
        {
          'type': 'paragraph',
          'content': [
            text('123'),
            text(' '),
            text('view images 2', link: images),
            text(' '),
            text('view video', link: video),
          ],
        },
        paragraph('456'),
      ]),
    );

    final doc = h.editor.state.doc;
    expect(mediaLinkNodes(doc), isEmpty);
    expect(doc.content.map((node) => node.type).toList(), [
      'paragraph',
      'image',
      'image',
      'video',
      'paragraph',
    ]);
    final restored = mediaNodes(doc);
    expect(restored.map((node) => node.attrs['src']).toList(), [
      'image-1.png',
      'image-2.png',
      'video-1.mp4',
    ]);
    expect(restored.map((node) => node.attrs['name']).toList(), [
      'one',
      'two',
      'clip',
    ]);
    expect(restored.map((node) => node.attrs['displayMode']).toList(), [
      'text',
      'text',
      'text',
    ]);
  });

  test('changing a media node to text keeps it switchable', () async {
    final h = host(
      docJson([paragraph('hello'), media('image', 'image-1.png', 'one')]),
    );
    int? position;
    h.editor.state.doc.descendants((node, at, parent, index) {
      if (node.type == 'image') position = at;
      return true;
    });
    expect(position, isNotNull);
    h.editor.setSelection(ft.NodeSelection(h.editor.state.doc, position!));

    await h.exec(EditorCommand.setMediaDisplay, {'mode': 'text'});

    var doc = h.editor.state.doc;
    expect(mediaLinkNodes(doc), isEmpty);
    var images = nodesOf(doc, 'image');
    expect(images, hasLength(1));
    expect(images.single.attrs['displayMode'], 'text');

    int? at;
    doc.descendants((node, position, parent, index) {
      if (node.type == 'image') at = position;
      return true;
    });
    h.editor.setSelection(ft.NodeSelection(doc, at!));
    await h.exec(EditorCommand.setMediaDisplay, {'mode': 'thumbnail'});
    doc = h.editor.state.doc;
    images = nodesOf(doc, 'image');
    expect(images.single.attrs['displayMode'], 'thumbnail');

    h.editor.setSelection(ft.NodeSelection(doc, at!));
    await h.exec(EditorCommand.setMediaDisplay, {'mode': 'large'});
    doc = h.editor.state.doc;
    images = nodesOf(doc, 'image');
    expect(mediaLinkNodes(doc), isEmpty);
    expect(images.single.attrs['displayMode'], isNull);
  });
}

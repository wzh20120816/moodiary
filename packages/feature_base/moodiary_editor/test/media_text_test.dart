import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tiptap/flutter_tiptap.dart' as ft;
import 'package:moodiary_content/moodiary_content.dart';
import 'package:moodiary_editor/moodiary_editor.dart';
import 'package:moodiary_i18n/moodiary_i18n.dart';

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

  MediaLink? mediaLinkOf(ft.Node node) {
    for (final mark in node.marks) {
      if (mark.type != 'link') continue;
      final href = mark.attrs['href'];
      final link = MediaLink.parse(href is String ? href : null);
      if (link != null) return link;
    }
    return null;
  }

  List<ft.Node> mediaLinkNodes(ft.Node doc) {
    final nodes = <ft.Node>[];
    doc.descendants((node, position, parent, index) {
      if (mediaLinkOf(node) != null) nodes.add(node);
      return true;
    });
    return nodes;
  }

  test('legacy text media becomes ordered per-type inline links', () {
    final h = host(
      docJson([
        paragraph('123'),
        media('image', 'image-1.png', 'one', displayMode: 'text'),
        media('image', 'image-2.png', 'two', displayMode: 'text'),
        media('video', 'video-1.mp4', 'clip', displayMode: 'text'),
        paragraph('456'),
      ]),
    );

    final doc = h.editor.state.doc;
    final t = l10n.editor.toolbar;
    final links = mediaLinkNodes(doc);
    expect(links, hasLength(2));
    expect(links.map((node) => node.text).toList(), [
      '${t.viewImage}${t.mediaItemCount(count: 2)}',
      t.viewVideo,
    ]);
    final image = mediaLinkOf(links[0])!;
    expect(image.kind, MediaKind.image);
    expect(image.items.map((item) => item.src), ['image-1.png', 'image-2.png']);
    final video = mediaLinkOf(links[1])!;
    expect(video.kind, MediaKind.video);
    expect(video.items.single.src, 'video-1.mp4');

    final content = TiptapContent.parse(doc.toJsonString());
    expect(content.media.images, ['image-1.png', 'image-2.png']);
    expect(content.media.videos, ['video-1.mp4']);
    expect(content.mediaNames['image-1.png'], 'one');
    expect(content.mediaNames['video-1.mp4'], 'clip');
  });

  test('setting the selected image to text converts it in place', () async {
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

    final doc = h.editor.state.doc;
    final links = mediaLinkNodes(doc);
    expect(links, hasLength(1));
    expect(mediaLinkOf(links.single)!.kind, MediaKind.image);
    expect(mediaLinkOf(links.single)!.items.single.src, 'image-1.png');
    var images = 0;
    doc.descendants((node, at, parent, index) {
      if (node.type == 'image') images++;
      return true;
    });
    expect(images, 0);
  });
}

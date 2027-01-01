import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary_content/moodiary_content.dart';
import 'package:moodiary_data/moodiary_data.dart';
import 'package:moodiary_models/moodiary_models.dart';
import 'package:moodiary_storage/moodiary_storage.dart';
import 'package:moodiary_storage/testing.dart';

void main() {
  setUp(() {
    KVStore.installForTesting(MemoryKVStorage());
    addTearDown(KVStore.resetForTesting);
  });

  test('media links keep their home media rows', () async {
    final db = MoodiaryDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DiaryRepository(db);
    final link = MediaLink(MediaKind.image, const [
      MediaLinkItem(src: 'image-1.png', name: 'one'),
    ]);
    final diary = Diary(
      id: 'media-link-diary',
      content: jsonEncode({
        'type': 'doc',
        'attrs': {'v': 3},
        'content': [
          {
            'type': 'paragraph',
            'content': [
              {'type': 'text', 'text': 'hello '},
              {
                'type': 'text',
                'text': 'view image',
                'marks': [
                  {
                    'type': 'link',
                    'attrs': {'href': link.href},
                  },
                ],
              },
            ],
          },
        ],
      }),
      contentText: 'hello ',
      time: DateTime.utc(2026, 1, 1),
      lastModified: DateTime.utc(2026, 1, 1),
      show: true,
      imageName: const [],
      audioName: const [],
      videoName: const [],
      type: 'tiptap',
    );

    final derived = withDerivedMedia(diary);
    expect(derived.imageName, ['image-1.png']);
    await repo.insertADiary(derived);

    final saved = await repo.getDiaryByBusinessId(diary.id);
    expect(saved, isNotNull);
    expect(saved!.imageName, ['image-1.png']);
    final summary = (await repo.getDiarySummariesByCategory()).single;
    expect(summary.visualMedia.single.name, 'image-1.png');
    expect(summary.imageCount, 1);
  });
}

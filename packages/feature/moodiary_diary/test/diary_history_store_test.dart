import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary_diary/src/application/diary_history.dart';
import 'package:moodiary_models/moodiary_models.dart';
import 'package:moodiary_platform/moodiary_platform.dart';

Diary diary(String id, String contentText) => Diary(
  id: id,
  content: '{}',
  contentText: contentText,
  time: DateTime(2025, 1, 1),
  lastModified: DateTime(2025, 1, 1),
  show: true,
  imageName: const [],
  audioName: const [],
  videoName: const [],
  type: 'tiptap',
);

void useTempAppSupport() {
  final root = Directory.systemTemp.createTempSync('diary-history-test');
  PlatformService.get().applicationSupportPath = root.path;
  addTearDown(() {
    PlatformService.resetForTesting();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
}

void main() {
  test('legacy UUIDv7 diary falls back to its creation time', () async {
    useTempAppSupport();

    // First 48 bits encode 2023-11-14T22:13:20Z, and the version nibble is 7.
    const id = '018bcfe5-6800-7000-8000-000000000001';
    final created = DiaryHistoryStore.createdAtOf(id);
    expect(created, isNotNull);
    final savedAt = created!.add(const Duration(days: 30));

    await DiaryHistoryStore.record(
      before: diary(id, 'old text'),
      after: diary(id, 'new text'),
      at: savedAt,
    );

    final history = await DiaryHistoryStore.read(id);
    expect(history, isNotNull);
    expect(history!.createdAt, created);
    expect(history.firstCompletedAt, created);
    expect(history.firstCompletedAt, isNot(savedAt));
    expect(history.entries.single.time, savedAt);
    expect(DiaryHistoryStore.createdAtOf('not-a-uuid'), isNull);
  });

  test('new diary records its first completion at the first save', () async {
    useTempAppSupport();

    const id = '018bcfe5-6800-7000-8000-000000000002';
    final created = DiaryHistoryStore.createdAtOf(id)!;
    final savedAt = created.add(const Duration(minutes: 2));

    await DiaryHistoryStore.record(
      before: diary(id, ''),
      after: diary(id, 'finished'),
      at: savedAt,
      firstSave: true,
    );

    var history = await DiaryHistoryStore.read(id);
    expect(history, isNotNull);
    expect(history!.createdAt, created);
    expect(history.firstCompletedAt, savedAt);
    expect(history.entries.single.time, savedAt);

    final editedAt = savedAt.add(const Duration(hours: 1));
    await DiaryHistoryStore.record(
      before: diary(id, 'finished'),
      after: diary(id, 'edited'),
      at: editedAt,
    );
    history = await DiaryHistoryStore.read(id);
    expect(history!.firstCompletedAt, savedAt);
    expect(history.entries.last.time, editedAt);
  });
}

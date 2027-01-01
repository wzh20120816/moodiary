import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:moodiary_files/moodiary_files.dart';
import 'package:moodiary_i18n/moodiary_i18n.dart';
import 'package:moodiary_models/moodiary_models.dart';

/// One saved edit with human-readable summaries of what changed.
class DiaryHistoryEntry {
  final DateTime time;
  final List<String> changes;

  const DiaryHistoryEntry({required this.time, required this.changes});

  Map<String, Object?> toJson() => {
    'time': time.toIso8601String(),
    'changes': changes,
  };

  static DiaryHistoryEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final time = DateTime.tryParse(json['time'] as String? ?? '');
    final rawChanges = json['changes'];
    if (time == null || rawChanges is! List) return null;
    final changes = rawChanges.whereType<String>().toList();
    if (changes.isEmpty) return null;
    return DiaryHistoryEntry(time: time, changes: changes);
  }
}

class DiaryHistory {
  final DateTime? createdAt;
  final DateTime? firstCompletedAt;
  final List<DiaryHistoryEntry> entries;

  const DiaryHistory({
    required this.createdAt,
    required this.firstCompletedAt,
    required this.entries,
  });

  Map<String, Object?> toJson() => {
    'createdAt': createdAt?.toIso8601String(),
    'firstCompletedAt': firstCompletedAt?.toIso8601String(),
    'entries': [for (final entry in entries) entry.toJson()],
  };

  static DiaryHistory? fromJson(Object? json) {
    if (json is! Map) return null;
    final rawEntries = json['entries'];
    final entries = <DiaryHistoryEntry>[
      if (rawEntries is List)
        for (final raw in rawEntries) ?DiaryHistoryEntry.fromJson(raw),
    ];
    return DiaryHistory(
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      firstCompletedAt: DateTime.tryParse(
        json['firstCompletedAt'] as String? ?? '',
      ),
      entries: entries,
    );
  }
}

/// Local change log for a diary, stored as JSON under the app data directory.
abstract final class DiaryHistoryStore {
  static const _maxEntries = 300;
  static Future<void> _pending = Future.value();

  static String _directoryPath() =>
      '${AppFiles.dataDirectory}${Platform.pathSeparator}diary-history';

  static String _filePath(String id) {
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return '${_directoryPath()}${Platform.pathSeparator}$safe.json';
  }

  static Directory _directory() => Directory(_directoryPath());

  static Future<DiaryHistory?> read(String id) =>
      _pending.then((_) => _readFile(id));

  static Future<void> record({
    required Diary? before,
    required Diary after,
    required DateTime at,
    bool firstSave = false,
  }) {
    final write = _pending.then(
      (_) =>
          _record(before: before, after: after, at: at, firstSave: firstSave),
    );
    _pending = write.catchError((_) {});
    return write;
  }

  static Future<void> _record({
    required Diary? before,
    required Diary after,
    required DateTime at,
    required bool firstSave,
  }) async {
    if (after.id.isEmpty) return;
    final existing = await _readFile(after.id);
    final changes = before == null
        ? <String>[l10n.diary.historyCreated]
        : _diff(before, after);
    if (changes.isEmpty) return;
    final entries = [
      ...?existing?.entries,
      DiaryHistoryEntry(time: at, changes: changes),
    ];
    if (entries.length > _maxEntries) {
      entries.removeRange(0, entries.length - _maxEntries);
    }
    final createdAt = existing?.createdAt ?? createdAtOf(after.id) ?? at;
    final history = DiaryHistory(
      createdAt: createdAt,
      // Newer histories have no first-save entry until the first write. Older
      // diaries written before change tracking used their creation time.
      firstCompletedAt:
          existing?.firstCompletedAt ?? (firstSave ? at : createdAt),
      entries: entries,
    );
    await _writeFile(after.id, history);
  }

  /// Reads the creation time from a UUIDv7 id, or returns null for other ids.
  static DateTime? createdAtOf(String id) {
    final hex = id.replaceAll('-', '');
    if (hex.length != 32 || hex[12].toLowerCase() != '7') return null;
    final millis = int.tryParse(hex.substring(0, 12), radix: 16);
    if (millis == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal();
  }

  static Future<DiaryHistory?> _readFile(String id) async {
    try {
      final file = File(_filePath(id));
      if (!await file.exists()) return null;
      final raw = jsonDecode(await file.readAsString());
      return DiaryHistory.fromJson(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeFile(String id, DiaryHistory history) async {
    await _directory().create(recursive: true);
    final path = _filePath(id);
    final temp = File('$path.tmp');
    await temp.writeAsString(jsonEncode(history.toJson()));
    await temp.rename(path);
  }

  static List<String> _diff(Diary before, Diary after) {
    final changes = <String>[];
    if (before.contentText != after.contentText) {
      final (added, removed) = _charDelta(
        before.contentText,
        after.contentText,
      );
      changes.add(l10n.diary.historyText(added: added, removed: removed));
    } else if (before.content != after.content) {
      changes.add(l10n.diary.historyFormat);
    }
    if (_delta(before.imageName, after.imageName) case (
      final added,
      final removed,
    )) {
      changes.add(l10n.diary.historyImages(added: added, removed: removed));
    }
    if (_delta(before.videoName, after.videoName) case (
      final added,
      final removed,
    )) {
      changes.add(l10n.diary.historyVideos(added: added, removed: removed));
    }
    if (_delta(before.audioName, after.audioName) case (
      final added,
      final removed,
    )) {
      changes.add(l10n.diary.historyAudio(added: added, removed: removed));
    }
    if (_delta(before.fileName, after.fileName) case (
      final added,
      final removed,
    )) {
      changes.add(
        l10n.diary.historyAttachments(added: added, removed: removed),
      );
    }
    if (before.categoryId != after.categoryId) {
      changes.add(
        l10n.diary.historyFieldChanged(field: l10n.editor.meta.category),
      );
    }
    if (before.mood != after.mood) {
      changes.add(l10n.diary.historyFieldChanged(field: l10n.editor.meta.mood));
    }
    if (before.weather != after.weather) {
      changes.add(
        l10n.diary.historyFieldChanged(field: l10n.editor.meta.weather),
      );
    }
    if (before.placeId != after.placeId) {
      changes.add(
        l10n.diary.historyFieldChanged(field: l10n.editor.meta.place),
      );
    }
    if (!const SetEquality<String>().equals(
      before.tagIds.toSet(),
      after.tagIds.toSet(),
    )) {
      changes.add(l10n.diary.historyFieldChanged(field: l10n.editor.meta.tag));
    }
    if (before.time != after.time) changes.add(l10n.diary.historyTimeChanged);
    return changes;
  }

  static (int, int)? _delta(List<String> before, List<String> after) {
    final old = before.toSet();
    final next = after.toSet();
    final added = next.difference(old).length;
    final removed = old.difference(next).length;
    if (added == 0 && removed == 0) return null;
    return (added, removed);
  }

  static (int, int) _charDelta(String before, String after) {
    final a = before.runes.toList();
    final b = after.runes.toList();
    final minLength = a.length < b.length ? a.length : b.length;
    var prefix = 0;
    while (prefix < minLength && a[prefix] == b[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < minLength - prefix &&
        a[a.length - 1 - suffix] == b[b.length - 1 - suffix]) {
      suffix++;
    }
    return (b.length - prefix - suffix, a.length - prefix - suffix);
  }
}

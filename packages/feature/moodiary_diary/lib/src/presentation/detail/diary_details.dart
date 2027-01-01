import 'package:moodiary_i18n/moodiary_i18n.dart';
import 'package:moodiary_models/moodiary_models.dart';
import 'package:moodiary_utils/moodiary_utils.dart';
import 'package:mui/mui.dart';

import '../../application/diary_history.dart';

class DiaryDetailsSheet extends StatelessWidget {
  final Diary diary;
  final DateTime createdAt;
  final DateTime? firstCompletedAt;
  final VoidCallback onMore;

  const DiaryDetailsSheet({
    super.key,
    required this.diary,
    required this.createdAt,
    required this.firstCompletedAt,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = context.theme;
    final notRecorded = l10n.diary.detailsNotRecorded;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const .fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(
              l10n.diary.details,
              style: theme.typography.titleMedium.emphasized.text,
            ),
            const SizedBox(height: 16),
            _InfoRow(
              label: l10n.diary.detailsCreatedAt,
              value: TimeFormat.fullDateTime(createdAt),
            ),
            const SizedBox(height: 12),
            _InfoRow(
              label: l10n.diary.detailsFirstCompletedAt,
              value: firstCompletedAt == null
                  ? notRecorded
                  : TimeFormat.fullDateTime(firstCompletedAt!),
            ),
            const SizedBox(height: 12),
            _InfoRow(
              label: l10n.diary.detailsLastModifiedAt,
              value: TimeFormat.fullDateTime(diary.lastModified),
            ),
            const SizedBox(height: 20),
            MButton(
              label: l10n.diary.detailsMore,
              variant: .tonal,
              icon: const Icon(LucideIcons.history),
              expand: true,
              onPressed: onMore,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final typo = context.theme.typography;
    return Row(
      crossAxisAlignment: .start,
      spacing: 12,
      children: [
        Expanded(child: Text(label, style: typo.bodyMedium.textMuted)),
        Expanded(
          flex: 2,
          child: Text(value, textAlign: .end, style: typo.bodyMedium.text),
        ),
      ],
    );
  }
}

class DiaryHistoryPage extends StatefulWidget {
  final Diary diary;

  const DiaryHistoryPage({super.key, required this.diary});

  @override
  State<DiaryHistoryPage> createState() => _DiaryHistoryPageState();
}

class _DiaryHistoryPageState extends State<DiaryHistoryPage> {
  late final Future<DiaryHistory?> _history = DiaryHistoryStore.read(
    widget.diary.id,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MScaffold(
      appBar: MAppBar(title: Text(l10n.diary.historyTitle)),
      body: FutureBuilder<DiaryHistory?>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: MSpinner.page());
          }
          final entries = snapshot.data?.entries ?? const [];
          if (entries.isEmpty) {
            return MEmptyState(
              icon: LucideIcons.history,
              title: l10n.diary.historyEmpty,
            );
          }
          final newestFirst = entries.reversed.toList();
          return ListView.separated(
            padding: .fromLTRB(
              12,
              12,
              12,
              12 + MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: newestFirst.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) =>
                _HistoryTile(entry: newestFirst[index]),
          );
        },
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final DiaryHistoryEntry entry;

  const _HistoryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final typo = context.theme.typography;
    return MSurface(
      child: Padding(
        padding: const .all(12),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 4,
          children: [
            Text(
              TimeFormat.fullDateTime(entry.time),
              style: typo.labelMedium.textMuted,
            ),
            for (final change in entry.changes)
              Text('• $change', style: typo.bodyMedium.text),
          ],
        ),
      ),
    );
  }
}

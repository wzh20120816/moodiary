import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moodiary_i18n/moodiary_i18n.dart';
import 'package:moodiary_platform/moodiary_platform.dart';
import 'package:moodiary_storage/moodiary_storage.dart';
import 'package:mui/mui.dart';
import 'package:url_launcher/url_launcher.dart';

const amapPrivacyPolicyUrl = 'https://lbs.amap.com/pages/privacy/';

Future<void>? _prompt;

/// Shows the AMap SDK privacy choice once when an Android key is available.
class AmapConsentPrompt extends ConsumerStatefulWidget {
  final Widget child;
  final bool enabled;

  const AmapConsentPrompt({
    super.key,
    required this.child,
    this.enabled = true,
  });

  @override
  ConsumerState<AmapConsentPrompt> createState() => _AmapConsentPromptState();
}

class _AmapConsentPromptState extends ConsumerState<AmapConsentPrompt> {
  @override
  void initState() {
    super.initState();
    if (widget.enabled) _schedulePrompt();
  }

  @override
  void didUpdateWidget(covariant AmapConsentPrompt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) _schedulePrompt();
  }

  void _schedulePrompt() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePrompt());
  }

  Future<void> _maybePrompt() async {
    if (!widget.enabled || !mounted || !Platform.isAndroid) return;
    if ((MoodiaryKVs.amapPrivacyConsent.get() ?? '').isNotEmpty) return;
    if (_prompt != null) return;
    final future = _promptOnce();
    _prompt = future;
    try {
      await future;
    } finally {
      if (identical(_prompt, future)) _prompt = null;
    }
  }

  Future<void> _promptOnce() async {
    final configured = await ref.read(amapSdkConfiguredProvider.future);
    if (!mounted || !configured) return;
    if ((MoodiaryKVs.amapPrivacyConsent.get() ?? '').isNotEmpty) return;
    final accepted = await MAlert.show<bool>(
      context,
      title: context.l10n.diary.mapAmapConsentTitle,
      content: const _AmapConsentContent(),
      barrierDismissible: false,
      actions: [
        MAction(
          label: context.l10n.diary.mapAmapDecline,
          role: .cancel,
          value: false,
        ),
        MAction(
          label: context.l10n.diary.mapAmapEnable,
          role: .confirm,
          value: true,
          isPrimary: true,
        ),
      ],
    );
    if (accepted == null) return;
    MoodiaryKVs.amapPrivacyConsent.set(
      accepted ? amapConsentAccepted : amapConsentDeclined,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AmapConsentContent extends StatelessWidget {
  const _AmapConsentContent();

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        Text(
          context.l10n.diary.mapAmapConsentBody,
          style: theme.typography.bodyMedium.textMuted,
        ),
        const SizedBox(height: 10),
        MInkWell(
          onTap: () => launchUrl(
            Uri.parse(amapPrivacyPolicyUrl),
            mode: .externalApplication,
          ),
          child: Text(
            context.l10n.diary.mapAmapPrivacyPolicy,
            style: theme.typography.bodyMedium.text.copyWith(
              color: theme.colors.accentText,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ],
    );
  }
}

import 'dart:io';

import 'package:moodiary_native/moodiary_native.dart';
import 'package:moodiary_storage/moodiary_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'amap.g.dart';

const amapConsentAccepted = 'accepted';
const amapConsentDeclined = 'declined';

@riverpod
Future<bool> amapSdkConfigured(Ref ref) async {
  if (!Platform.isAndroid) return false;
  try {
    return await AmapSdkApi().isConfigured();
  } catch (_) {
    return false;
  }
}

@riverpod
Future<bool> amapAndroidAvailable(Ref ref) async {
  if (!Platform.isAndroid) return false;
  if (ref.watch(kvValueProvider(MoodiaryKVs.amapPrivacyConsent)) !=
      amapConsentAccepted) {
    return false;
  }
  return ref.watch(amapSdkConfiguredProvider.future);
}

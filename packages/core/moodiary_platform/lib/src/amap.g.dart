// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'amap.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(amapSdkConfigured)
final amapSdkConfiguredProvider = AmapSdkConfiguredProvider._();

final class AmapSdkConfiguredProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  AmapSdkConfiguredProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'amapSdkConfiguredProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$amapSdkConfiguredHash();

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    return amapSdkConfigured(ref);
  }
}

String _$amapSdkConfiguredHash() => r'11de9e447a20c2545edcff964783d313d02ca081';

@ProviderFor(amapAndroidAvailable)
final amapAndroidAvailableProvider = AmapAndroidAvailableProvider._();

final class AmapAndroidAvailableProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  AmapAndroidAvailableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'amapAndroidAvailableProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$amapAndroidAvailableHash();

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    return amapAndroidAvailable(ref);
  }
}

String _$amapAndroidAvailableHash() =>
    r'47eb56029923a1338a0d9d15d3ea752958cb5619';

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:collection/collection.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:moodiary_components/moodiary_components.dart';
import 'package:moodiary_data/moodiary_data.dart';
import 'package:moodiary_i18n/moodiary_i18n.dart';
import 'package:moodiary_models/moodiary_models.dart';
import 'package:moodiary_native/moodiary_native.dart';
import 'package:moodiary_platform/moodiary_platform.dart';
import 'package:moodiary_preferences/moodiary_preferences.dart';
import 'package:moodiary_storage/moodiary_storage.dart';
import 'package:moodiary_utils/moodiary_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../place/place_editor.dart';
import '../widget/diary_entry_tile.dart';
import 'amap_consent.dart';
import 'android_amap_map.dart';
import 'footprint_widgets.dart';
import 'map_tiles.dart';

part 'mobile_map_page.g.dart';

typedef Footprint = ({Place place, PlaceFootprint stat});

@riverpod
Future<List<Footprint>> footprints(Ref ref) async {
  final (places, stats) = await (
    ref.watch(placeControllerProvider.future),
    ref.watch(placeFootprintsProvider.future),
  ).wait;
  return [
    for (final p in places)
      if (stats[p.id] case final s?) (place: p, stat: s),
  ];
}

typedef _Camera = ({LatLng center, double zoom});

const double _kCardHeight = 280;
const double _kCardInset = 16;
const double _kFitMaxZoom = 13;
const double _kFocusZoom = 14;

String _range(DateTime first, DateTime last) {
  final a = TimeFormat.yearMonth(first);
  final b = TimeFormat.yearMonth(last);
  return a == b ? a : '$a – $b';
}

CameraFit _fitOf(List<Footprint> fps, EdgeInsets padding) =>
    CameraFit.coordinates(
      coordinates: [for (final fp in fps) placeCoordinates(fp.place)],
      padding: padding,
      maxZoom: _kFitMaxZoom,
    );

class MobileMapPage extends ConsumerStatefulWidget {
  const MobileMapPage({super.key});

  @override
  ConsumerState<MobileMapPage> createState() => _MobileMapPageState();
}

class _MobileMapPageState extends ConsumerState<MobileMapPage>
    with TickerProviderStateMixin {
  late final _expand = AnimationController(vsync: this)
    ..addStatusListener(_onExpandStatus);
  late final _progress = CurvedAnimation(parent: _expand, curve: Curves.linear);
  late final _camera = AnimationController(vsync: this)
    ..addListener(_tweenCamera);
  final _source = MoodiaryKVs.mapTileSource.getNotifier();

  MapController _map = MapController();
  final _amap = AmapMapController();
  CameraFit? _initialFit;
  bool _mapReady = false;
  bool _errorShown = false;
  bool _cardMoved = false;
  String? _selectedPlaceId;
  ({_Camera from, _Camera to})? _cameraTween;
  LatLng? _nativeCenter;
  double? _nativeZoom;

  static const _programmaticSources = {
    MapEventSource.mapController,
    MapEventSource.fitCamera,
    MapEventSource.nonRotatedSizeChange,
    MapEventSource.interactiveFlagsChanged,
    MapEventSource.custom,
  };

  List<Footprint> get _fps => ref.read(footprintsProvider).value ?? const [];

  Size get _screen => MediaQuery.sizeOf(context);

  Size get _cardSize => Size(_screen.width - _kCardInset * 2, _kCardHeight);

  _Camera get _current {
    if (_usingNative && _nativeCenter != null && _nativeZoom != null) {
      return (center: _nativeCenter!, zoom: _nativeZoom!);
    }
    return (center: _map.camera.center, zoom: _map.camera.zoom);
  }

  bool get _amapAvailable =>
      ref.read(amapAndroidAvailableProvider).value ?? false;

  bool get _usingNative {
    final source = MapTileSource.of(_source.value);
    return source == .amap && _amapAvailable;
  }

  bool get _mapAvailable {
    if (_usingNative) return true;
    final source = MapTileSource.of(_source.value);
    final tiandituKey =
        ref.read(secretKvProvider(MoodiarySecureKVs.tiandituKey)).value ?? '';
    final amapKey =
        ref.read(secretKvProvider(MoodiarySecureKVs.amapKey)).value ?? '';
    return mapAvailable(source, tiandituKey, amapKey);
  }

  @override
  void initState() {
    super.initState();
    _source.addListener(_onSourceChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = context.theme.motion;
    _expand.duration = motion.long;
    _expand.reverseDuration = motion.medium;
    _progress.curve = motion.emphasized;
    _progress.reverseCurve = motion.emphasized.flipped;
  }

  @override
  void dispose() {
    _source.removeListener(_onSourceChanged);
    _progress.dispose();
    _expand.dispose();
    _camera.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onSourceChanged() {
    _resetMap();
    setState(() => _errorShown = false);
    _collapseIfUnavailable();
  }

  void _onMapReady() => _mapReady = true;

  void _onNativeReady() => _mapReady = true;

  void _onNativeCamera(AmapCamera camera) {
    _nativeCenter = LatLng(camera.latitude, camera.longitude);
    _nativeZoom = camera.zoom;
    if (!_expand.isDismissed && !_cardMoved && camera.byGesture) {
      setState(() => _cardMoved = true);
    }
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (_errorShown) return;
    _errorShown = true;
    toast.error(message: l10n.diary.mapLoadFailed);
  }

  void _onMapEvent(MapEvent event) {
    if (!_expand.isDismissed || _cardMoved || event is! MapEventMove) return;
    if (_programmaticSources.contains(event.source)) return;
    setState(() => _cardMoved = true);
  }

  void _onExpandStatus(AnimationStatus status) {
    if (status.isDismissed) _cardMoved = false;
    setState(() {});
  }

  void _tweenCamera() {
    final tween = _cameraTween;
    if (tween == null) return;
    final t = context.theme.motion.emphasized.transform(_camera.value);
    _map.move(
      LatLng(
        lerpDouble(tween.from.center.latitude, tween.to.center.latitude, t)!,
        lerpDouble(tween.from.center.longitude, tween.to.center.longitude, t)!,
      ),
      lerpDouble(tween.from.zoom, tween.to.zoom, t)!,
    );
  }

  void _animateCamera(_Camera to, Duration duration) {
    if (!_mapReady) return;
    if (_usingNative) {
      _camera.stop();
      _amap.animateTo(to.center, to.zoom, duration);
      return;
    }
    _cameraTween = (from: _current, to: to);
    _camera
      ..duration = duration
      ..forward(from: 0);
  }

  _Camera _fitCamera(EdgeInsets padding, Size size) {
    final base = _usingNative
        ? MapCamera(
            crs: const Epsg3857(),
            center: _nativeCenter ?? const LatLng(0, 0),
            zoom: _nativeZoom ?? 3,
            rotation: 0,
            nonRotatedSize: size,
            minZoom: 3,
            maxZoom: 18,
          )
        : _map.camera.withNonRotatedSize(size);
    final camera = _fitOf(_fps, padding).fit(base);
    return (center: camera.center, zoom: camera.zoom);
  }

  _Camera _cardOverview() => _fitCamera(const .all(36), _cardSize);

  _Camera _fullOverview() {
    final insets = MediaQuery.paddingOf(context);
    return _fitCamera(
      .fromLTRB(48, insets.top + 72, 48, insets.bottom + 56),
      _screen,
    );
  }

  void _expandMap() {
    if (!_mapReady || !_expand.isDismissed) return;
    _animateCamera(_fullOverview(), context.theme.motion.long);
    _expand.forward();
  }

  void _collapse() {
    if (_expand.isDismissed || _expand.status == .reverse) return;
    if (!_mapReady || _fps.isEmpty) {
      _expand.value = 0;
      return;
    }
    _animateCamera(_cardOverview(), context.theme.motion.medium);
    _expand.reverse();
  }

  void _collapseIfUnavailable() {
    if (!_mapAvailable) _collapse();
  }

  void _resetCard() {
    _animateCamera(_cardOverview(), context.theme.motion.long);
    setState(() => _cardMoved = false);
  }

  void _resetMap() {
    final old = _map;
    _map = MapController();
    _mapReady = false;
    _initialFit = null;
    _cameraTween = null;
    _nativeCenter = null;
    _nativeZoom = null;
    _camera.stop();
    _expand.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _openPlace(Footprint fp) async {
    setState(() => _selectedPlaceId = fp.place.id);
    await MSheet.show<void>(
      context,
      builder: (_) => _PlaceSheet(placeId: fp.place.id),
    );
    if (mounted) setState(() => _selectedPlaceId = null);
  }

  void _onPlaceTap(Footprint fp) {
    if (_mapAvailable && !_expand.isAnimating) {
      _animateCamera((
        center: placeCoordinates(fp.place),
        zoom: math.max(_current.zoom, _kFocusZoom),
      ), context.theme.motion.long);
      if (_expand.isDismissed) setState(() => _cardMoved = true);
    }
    _openPlace(fp);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(footprintsProvider, (prev, next) {
      final hadPlaces = prev?.value?.isNotEmpty ?? false;
      if (hadPlaces && (next.value?.isEmpty ?? false)) _resetMap();
    });
    ref.listen(secretKvProvider(MoodiarySecureKVs.tiandituKey), (_, _) {
      _errorShown = false;
      _collapseIfUnavailable();
    });
    ref.listen(secretKvProvider(MoodiarySecureKVs.amapKey), (_, _) {
      _errorShown = false;
      _collapseIfUnavailable();
    });
    ref.watch(amapAndroidAvailableProvider);
    ref.listen(amapAndroidAvailableProvider, (_, _) {
      _resetMap();
      if (mounted) setState(() => _errorShown = false);
      _collapseIfUnavailable();
    });
    final async = ref.watch(footprintsProvider);
    final keyAsync = ref.watch(secretKvProvider(MoodiarySecureKVs.tiandituKey));
    final amapKeyAsync = ref.watch(secretKvProvider(MoodiarySecureKVs.amapKey));
    return AmapConsentPrompt(
      enabled: MapTileSource.of(_source.value) == .amap,
      child: PopScope(
        canPop: _expand.isDismissed,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _collapse();
        },
        child: MScaffold(
          appBar: async.hasValue ? null : _appBar(context),
          body: async.buildLoading(
            data: (fps) => _buildBody(context, fps, keyAsync, amapKeyAsync),
          ),
        ),
      ),
    );
  }

  MAppBar _appBar(BuildContext context) =>
      MAppBar(title: Text(context.l10n.diary.mapTitle));

  Widget _buildBody(
    BuildContext context,
    List<Footprint> fps,
    AsyncValue<String?> keyAsync,
    AsyncValue<String?> amapKeyAsync,
  ) {
    final header = _appBar(context);
    if (fps.isEmpty) {
      return Column(
        children: [
          header,
          Expanded(
            child: MEmptyState(
              icon: LucideIcons.mapPinned,
              title: context.l10n.diary.mapEmpty,
            ),
          ),
        ],
      );
    }

    final l10n = context.l10n;
    final source = MapTileSource.of(_source.value);
    final tiandituKey = keyAsync.value ?? '';
    final amapKey = amapKeyAsync.value ?? '';
    final nativeMap = source == .amap && _amapAvailable;
    final hasMap = nativeMap || mapAvailable(source, tiandituKey, amapKey);
    final sorted = [...fps]
      ..sort((a, b) => b.stat.count.compareTo(a.stat.count));

    final list = ListView.builder(
      padding: .fromLTRB(_kCardInset, 12, _kCardInset, context.safeBottom + 16),
      itemCount: sorted.length,
      itemBuilder: (context, i) =>
          _PlaceTile(fp: sorted[i], onTap: () => _onPlaceTap(sorted[i])),
    );

    final cover = switch (source) {
      null => MapCover(
        message: l10n.diary.mapChooseSource,
        actions: [
          for (final s in MapTileSource.values)
            MButton(
              variant: .neutral,
              label: s.label(context),
              onPressed: () => MoodiaryKVs.mapTileSource.set(s.name),
            ),
        ],
      ),
      _ when !hasMap && keyAsync.hasValue && amapKeyAsync.hasValue => MapCover(
        message: mapMissingKeyMessage(context, source),
        actions: [
          Builder(
            builder: (buttonContext) => MButton(
              variant: .tonal,
              label: l10n.diary.mapSource,
              onPressed: () => showMapSourcePicker(buttonContext),
            ),
          ),
        ],
      ),
      _ => null,
    };

    return Stack(
      children: [
        Column(
          crossAxisAlignment: .start,
          children: [
            header,
            const SizedBox(height: 4 + _kCardHeight),
            Padding(
              padding: const .fromLTRB(20, 16, 20, 0),
              child: Text(
                l10n.diary.mapPlaces,
                style: context.theme.typography.titleSmall.emphasized.text,
              ),
            ),
            Expanded(child: list),
          ],
        ),
        _buildMapLayer(
          context,
          fps,
          source: hasMap ? source : null,
          tiandituKey: tiandituKey,
          amapKey: amapKey,
          cover: cover,
          headerBottom:
              MediaQuery.paddingOf(context).top +
              MAppBar.toolbarHeightOf(context),
        ),
      ],
    );
  }

  Widget _buildMapLayer(
    BuildContext context,
    List<Footprint> fps, {
    required MapTileSource? source,
    required String tiandituKey,
    required String amapKey,
    required Widget? cover,
    required double headerBottom,
  }) {
    final theme = context.theme;
    final insets = MediaQuery.paddingOf(context);
    final interactive = !_expand.isAnimating;
    final nativeMap = _usingNative;
    final map = AnnotatedRegion(
      value: systemOverlayStyleOf(Brightness.light),
      child: nativeMap
          ? _buildNativeMap(context, fps, interactive)
          : FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCameraFit: _initialFit ??= _fitOf(fps, const .all(36)),
                minZoom: 3,
                maxZoom: 18,
                backgroundColor: theme.colors.fillSubtle,
                interactionOptions: InteractionOptions(
                  flags: interactive
                      ? InteractiveFlag.all & ~InteractiveFlag.rotate
                      : InteractiveFlag.none,
                ),
                onMapReady: _onMapReady,
                onMapEvent: _onMapEvent,
              ),
              children: [
                if (source != null)
                  ...mapTileLayers(
                    source,
                    tiandituKey: tiandituKey,
                    amapKey: amapKey,
                    retina: MediaQuery.devicePixelRatioOf(context) > 1,
                    onError: _onTileError,
                  ),
                MarkerLayer(
                  markers: [
                    for (final fp in fps)
                      Marker(
                        point: placeCoordinates(fp.place),
                        width: 52,
                        height: 52,
                        child: FootprintPin(
                          count: fp.stat.count,
                          color: placeIconColor(context, fp.place.icon),
                          selected: fp.place.id == _selectedPlaceId,
                          onTap: interactive ? () => _openPlace(fp) : null,
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );

    return AnimatedBuilder(
      animation: _progress,
      child: map,
      builder: (context, map) {
        final t = _progress.value;
        final card = Offset(_kCardInset, headerBottom + 4) & _cardSize;
        return Positioned.fromRect(
          rect: Rect.lerp(card, Offset.zero & _screen, t)!,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(
              lerpDouble(theme.containerRadius(.group), 0, t)!,
            ),
            clipBehavior: t >= 1 ? Clip.none : Clip.antiAlias,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(ignoring: !interactive, child: map),
                ),
                if (cover != null) Positioned.fill(child: cover),
                if (source != null) ...[
                  Positioned(
                    left: 8,
                    bottom: 8 + insets.bottom * t,
                    child: MapAttribution(source: source),
                  ),
                  if (t < 1)
                    _CardControls(
                      opacity: 1 - const Interval(0, 0.3).transform(t),
                      moved: _cardMoved,
                      onReset: _resetCard,
                      onExpand: _expandMap,
                    ),
                ],
                if (t > 0)
                  _ExpandedControls(
                    opacity: const Interval(0.55, 1).transform(t),
                    enabled: _expand.isCompleted,
                    onBack: _collapse,
                    onFitAll: () => _animateCamera(
                      _fullOverview(),
                      context.theme.motion.long,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNativeMap(
    BuildContext context,
    List<Footprint> fps,
    bool interactive,
  ) {
    final theme = context.theme;
    if (_nativeCenter == null || _nativeZoom == null) {
      final initial = _fitCamera(const .all(36), _cardSize);
      _nativeCenter = initial.center;
      _nativeZoom = initial.zoom;
    }
    final byId = {for (final fp in fps) fp.place.id: fp};
    return AmapMapView(
      initialCenter: _nativeCenter!,
      initialZoom: _nativeZoom!,
      privacyAccepted: true,
      dark: theme.brightness == .dark,
      interactive: interactive,
      controller: _amap,
      markers: [
        for (final fp in fps)
          AmapMarkerPoint(
            id: fp.place.id,
            latitude: fp.place.latitude,
            longitude: fp.place.longitude,
          ),
      ],
      markerSize: const Size(52, 52),
      markerBuilder: (context, id) {
        final fp = byId[id];
        if (fp == null) return const SizedBox.shrink();
        return FootprintPin(
          count: fp.stat.count,
          color: placeIconColor(context, fp.place.icon),
          selected: fp.place.id == _selectedPlaceId,
          onTap: interactive ? () => _openPlace(fp) : null,
        );
      },
      onReady: _onNativeReady,
      onCamera: _onNativeCamera,
    );
  }
}

class _CardControls extends StatelessWidget {
  final double opacity;
  final bool moved;
  final VoidCallback onReset;
  final VoidCallback onExpand;

  const _CardControls({
    required this.opacity,
    required this.moved,
    required this.onReset,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Positioned(
      top: 10,
      right: 10,
      child: Opacity(
        opacity: opacity,
        child: Row(
          mainAxisSize: .min,
          children: [
            AnimatedSwitcher(
              duration: context.theme.motion.enter,
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: animation,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: moved
                  ? Padding(
                      padding: const .only(right: 8),
                      child: MCircleButton(
                        tone: .overlay,
                        elevated: true,
                        size: 36,
                        tooltip: l10n.diary.mapFitAll,
                        icon: const Icon(LucideIcons.scan),
                        onPressed: onReset,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            MCircleButton(
              tone: .overlay,
              elevated: true,
              size: 36,
              tooltip: l10n.diary.mapExpand,
              icon: const Icon(LucideIcons.maximize2),
              onPressed: onExpand,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpandedControls extends StatelessWidget {
  final double opacity;
  final bool enabled;
  final VoidCallback onBack;
  final VoidCallback onFitAll;

  const _ExpandedControls({
    required this.opacity,
    required this.enabled,
    required this.onBack,
    required this.onFitAll,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 8,
      left: 16,
      right: 16,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Opacity(
          opacity: opacity,
          child: Row(
            crossAxisAlignment: .start,
            children: [
              MCircleButton(
                tone: .overlay,
                elevated: true,
                size: 44,
                tooltip: context.muiL10n.back,
                icon: const Icon(LucideIcons.arrowLeft),
                onPressed: onBack,
              ),
              const Spacer(),
              Builder(
                builder: (buttonContext) => MCircleButtonGroup(
                  items: [
                    MCircleButtonItem(
                      icon: const Icon(LucideIcons.scan),
                      tooltip: l10n.diary.mapFitAll,
                      onPressed: onFitAll,
                    ),
                    MCircleButtonItem(
                      icon: const Icon(LucideIcons.layers),
                      tooltip: l10n.diary.mapSource,
                      onPressed: () => showMapSourcePicker(buttonContext),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaceTile extends StatelessWidget {
  final Footprint fp;
  final VoidCallback onTap;

  const _PlaceTile({required this.fp, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final radius = theme.containerBorderRadius(.group);
    return Padding(
      padding: const .only(bottom: 8),
      child: DecoratedBox(
        decoration: MuiShape.decoration(
          color: theme.colors.fillSubtle,
          borderRadius: radius,
        ),
        child: MInkWell(
          borderRadius: radius,
          onTap: onTap,
          child: MuiRadiusScope(
            radius: radius,
            child: Padding(
              padding: const .fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  PlaceBadge(place: fp.place),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      fp.place.name,
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: theme.typography.titleMedium.text,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    context.l10n.diary.timelineMonthCount(count: fp.stat.count),
                    style: theme.typography.labelLarge.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: theme.colors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceSheet extends ConsumerStatefulWidget {
  final String placeId;

  const _PlaceSheet({required this.placeId});

  @override
  ConsumerState<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends ConsumerState<_PlaceSheet> {
  late Future<List<Diary>> _diaries = _load();

  Future<List<Diary>> _load() =>
      ref.read(diaryRepositoryProvider).getDiariesAtPlace(widget.placeId);

  @override
  Widget build(BuildContext context) {
    ref.listen(footprintsProvider, (_, next) {
      if (next is! AsyncData<List<Footprint>>) return;
      if (next.value.any((fp) => fp.place.id == widget.placeId)) {
        setState(() => _diaries = _load());
      } else if (ModalRoute.of(context) case final route?) {
        Navigator.of(context).removeRoute(route);
      }
    });
    final fp = ref
        .watch(footprintsProvider)
        .value
        ?.firstWhereOrNull((fp) => fp.place.id == widget.placeId);
    if (fp == null) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .6,
      ),
      child: MSheetScaffold<void>(
        title: fp.place.name,
        subtitle:
            '${context.l10n.diary.timelineMonthCount(count: fp.stat.count)} · ${_range(fp.stat.first, fp.stat.last)}',
        icon: placeIconOf(fp.place.icon),
        slivers: [
          FutureBuilder<List<Diary>>(
            future: _diaries,
            builder: (context, snapshot) {
              final list = snapshot.data;
              if (list == null) {
                return const SliverToBoxAdapter(
                  child: SizedBox(height: 120, child: MSpinner.page()),
                );
              }
              return SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, i) =>
                    DiaryEntryTile(diary: list[i], showDate: true),
              );
            },
          ),
        ],
      ),
    );
  }
}

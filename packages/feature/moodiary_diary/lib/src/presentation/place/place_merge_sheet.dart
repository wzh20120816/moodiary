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

import '../map/amap_consent.dart';
import '../map/android_amap_map.dart';
import '../map/map_tiles.dart';
import 'place_editor.dart';

Future<({String keptId, String name})?> showPlaceMergeSheet(
  BuildContext context, {
  required List<Place> candidates,
}) {
  return MSheet.show<({String keptId, String name})>(
    context,
    width: 520,
    builder: (_) => _PlaceMergeSheet(candidates: candidates),
  );
}

class _PlaceMergeSheet extends ConsumerStatefulWidget {
  final List<Place> candidates;

  const _PlaceMergeSheet({required this.candidates});

  @override
  ConsumerState<_PlaceMergeSheet> createState() => _PlaceMergeSheetState();
}

class _PlaceMergeSheetState extends ConsumerState<_PlaceMergeSheet> {
  late String _keptId = widget.candidates.first.id;
  late final _controller = TextEditingController(
    text: widget.candidates.first.name,
  );
  bool _nameEdited = false;
  // Footprints exclude recycled diaries, but a merge also repoints those.
  late final _affected = ref
      .read(placeControllerProvider.notifier)
      .affectedDiaryCount([for (final p in widget.candidates) p.id]);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _finalName => _controller.text.trim();

  void _select(Place place) {
    setState(() {
      _keptId = place.id;
      if (!_nameEdited) _controller.text = place.name;
    });
  }

  Future<bool> _confirm() async {
    if (_finalName.isEmpty) {
      setState(() => _nameEdited = true);
      return false;
    }
    final l10n = context.l10n;
    final controller = ref.read(placeControllerProvider.notifier);
    final affectedCount = await controller.affectedDiaryCount([
      for (final place in widget.candidates) place.id,
    ]);
    if (!mounted) return false;
    return MAlert.confirm(
      context,
      title: l10n.diary.placeMergeConfirmTitle,
      message: l10n.diary.placeMergeConfirmMessage(
        name: _finalName,
        count: widget.candidates.length,
        diaries: affectedCount,
      ),
      confirmLabel: l10n.diary.placeMerge,
      isDestructive: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final source = MapTileSource.of(MoodiaryKVs.mapTileSource.get()!);
    final tiandituKey =
        ref.watch(secretKvProvider(MoodiarySecureKVs.tiandituKey)).value ?? '';
    final amapKey =
        ref.watch(secretKvProvider(MoodiarySecureKVs.amapKey)).value ?? '';
    final amapReady = ref.watch(amapAndroidAvailableProvider).value ?? false;
    final nativeMap = source == .amap && amapReady;

    return AmapConsentPrompt(
      enabled: source == .amap,
      child: ListenableBuilder(
        listenable: _controller,
        child: _buildChoices(source, tiandituKey, amapKey, nativeMap),
        builder: (context, child) =>
            MSheetScaffold<({String keptId, String name})>(
              icon: LucideIcons.merge,
              isDestructive: true,
              title: context.l10n.diary.placeMergeSheetTitle,
              subtitle: context.l10n.diary.placeMergeSheetSubtitle(
                count: widget.candidates.length - 1,
              ),
              actions: [
                MAction(label: context.l10n.common.cancel, role: .cancel),
                MAction(
                  label: context.l10n.diary.placeMerge,
                  role: .confirm,
                  isPrimary: true,
                  value: (keptId: _keptId, name: _finalName),
                  onSubmit: _confirm,
                ),
              ],
              child: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .stretch,
                children: [
                  child!,
                  const SizedBox(height: 12),
                  MField(
                    controller: _controller,
                    label: context.l10n.diary.placeMergeNameLabel,
                    errorText: _nameEdited && _finalName.isEmpty
                        ? context.l10n.diary.placeNameEmpty
                        : null,
                    autofocus:
                        !nativeMap &&
                        !mapAvailable(source, tiandituKey, amapKey),
                    textInputAction: .done,
                    onChanged: (_) {
                      if (!_nameEdited) setState(() => _nameEdited = true);
                    },
                  ),
                  if (context.theme.density.mode == .pointer)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: FutureBuilder(
                        future: _affected,
                        builder: (context, snapshot) => Text(
                          [
                            if (snapshot.data case final count?)
                              context.l10n.diary.placeMergeConfirmMessage(
                                name: _finalName,
                                count: widget.candidates.length,
                                diaries: count,
                              ),
                            context.l10n.diary.placeMergeUndoHint,
                          ].join(' '),
                          style: context.theme.typography.bodySmall.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
      ),
    );
  }

  Widget _buildChoices(
    MapTileSource? source,
    String tiandituKey,
    String amapKey,
    bool nativeMap,
  ) {
    final colors = context.theme.colors;
    final showMap = nativeMap || mapAvailable(source, tiandituKey, amapKey);
    final footprints = ref.watch(placeFootprintsProvider).value ?? const {};
    final kept = widget.candidates.firstWhere((place) => place.id == _keptId);
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        if (showMap) ...[
          _buildMap(source!, tiandituKey, amapKey, nativeMap),
          const SizedBox(height: 12),
        ],
        MFormSection(context.l10n.diary.placeMergeKeepLabel),
        const SizedBox(height: 6),
        MListGroup(
          children: [
            for (final place in widget.candidates)
              MListTile(
                key: ValueKey('place-merge-candidate-${place.id}'),
                leading: context.theme.density.mode == .pointer
                    ? Icon(
                        placeIconOf(place.icon),
                        color: placeIconColor(context, place.icon),
                        size: 18,
                      )
                    : PlaceBadge(place: place, size: 32),
                title: place.name,
                subtitle: _candidateSubtitle(
                  place,
                  kept,
                  footprints[place.id]?.count ?? 0,
                ),
                selected: place.id == _keptId,
                trailing: place.id == _keptId
                    ? Icon(
                        LucideIcons.check,
                        size: 18,
                        color: colors.accentText,
                      )
                    : null,
                onTap: () => _select(place),
              ),
          ],
        ),
      ],
    );
  }

  String _candidateSubtitle(Place place, Place kept, int count) {
    final countLabel = placeCountLabel(context, count);
    if (place.id == kept.id) return countLabel;
    final meters = distanceMeters(
      kept.latitude,
      kept.longitude,
      place.latitude,
      place.longitude,
    );
    final distanceLabel = context.l10n.diary.placeDistanceAway(
      distance: formatDistance(context, meters),
    );
    return '$countLabel · $distanceLabel';
  }

  Widget _buildMap(
    MapTileSource source,
    String tiandituKey,
    String amapKey,
    bool nativeMap,
  ) {
    final theme = context.theme;
    final kept = widget.candidates.firstWhere((p) => p.id == _keptId);
    final others = widget.candidates.where((p) => p.id != _keptId);
    LatLng point(Place p) => LatLng(p.latitude, p.longitude);
    return SizedBox(
      height: 160,
      child: MClip(
        borderRadius: theme.containerBorderRadius(.group),
        child: Stack(
          children: [
            if (nativeMap)
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : MediaQuery.sizeOf(context).width;
                  final fit =
                      CameraFit.coordinates(
                        coordinates: [
                          for (final place in widget.candidates)
                            LatLng(place.latitude, place.longitude),
                        ],
                        padding: const EdgeInsets.all(48),
                        maxZoom: 17,
                      ).fit(
                        MapCamera(
                          crs: const Epsg3857(),
                          center: const LatLng(0, 0),
                          zoom: 3,
                          rotation: 0,
                          nonRotatedSize: Size(width, 160),
                          minZoom: 3,
                          maxZoom: 18,
                        ),
                      );
                  return AmapMapView(
                    initialCenter: fit.center,
                    initialZoom: fit.zoom,
                    privacyAccepted: true,
                    dark: context.theme.brightness == .dark,
                    markers: [
                      for (final place in widget.candidates)
                        AmapMarkerPoint(
                          id: place.id,
                          latitude: place.latitude,
                          longitude: place.longitude,
                        ),
                    ],
                    polylines: [
                      if (theme.density.mode == .pointer)
                        for (final p in others)
                          AmapPolyline(
                            points: [
                              AmapPoint(
                                latitude: kept.latitude,
                                longitude: kept.longitude,
                              ),
                              AmapPoint(
                                latitude: p.latitude,
                                longitude: p.longitude,
                              ),
                            ],
                            color: placeIconColor(
                              context,
                              kept.icon,
                            ).toARGB32(),
                            width: 1.5,
                          ),
                    ],
                    markerSize: const Size(42, 42),
                    markerBuilder: (context, id) {
                      final place = widget.candidates
                          .where((p) => p.id == id)
                          .firstOrNull;
                      if (place == null) return const SizedBox.shrink();
                      return GestureDetector(
                        onTap: () => _select(place),
                        child: Center(
                          child: PlaceMarker(
                            place: place,
                            size: 30,
                            selected: place.id == _keptId,
                          ),
                        ),
                      );
                    },
                  );
                },
              )
            else
              FlutterMap(
                options: MapOptions(
                  initialCameraFit: CameraFit.coordinates(
                    coordinates: [
                      for (final place in widget.candidates)
                        LatLng(place.latitude, place.longitude),
                    ],
                    padding: const EdgeInsets.all(48),
                    maxZoom: 17,
                  ),
                  minZoom: 3,
                  maxZoom: 18,
                  backgroundColor: theme.colors.fillSubtle,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  ...mapTileLayers(
                    source,
                    tiandituKey: tiandituKey,
                    amapKey: amapKey,
                    retina: MediaQuery.devicePixelRatioOf(context) > 1,
                  ),
                  if (theme.density.mode == .pointer)
                    PolylineLayer(
                      polylines: [
                        for (final p in others)
                          Polyline(
                            points: [point(kept), point(p)],
                            color: placeIconColor(context, kept.icon),
                            strokeWidth: 1.5,
                            pattern: StrokePattern.dashed(
                              segments: const [4, 4],
                            ),
                          ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (theme.density.mode == .pointer && others.length == 1)
                        Marker(
                          point: LatLng(
                            (kept.latitude + others.first.latitude) / 2,
                            (kept.longitude + others.first.longitude) / 2,
                          ),
                          width: 96,
                          height: 24,
                          child: Transform.translate(
                            offset: const Offset(0, -22),
                            child: Center(
                              child: MSurface.floating(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Text(
                                  formatDistance(
                                    context,
                                    distanceMeters(
                                      kept.latitude,
                                      kept.longitude,
                                      others.first.latitude,
                                      others.first.longitude,
                                    ),
                                  ),
                                  style: theme.typography.bodySmall.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                      for (final p in widget.candidates)
                        Marker(
                          point: LatLng(p.latitude, p.longitude),
                          width: 42,
                          height: 42,
                          child: GestureDetector(
                            onTap: () => _select(p),
                            child: Center(
                              child: PlaceMarker(
                                place: p,
                                size: 30,
                                selected: p.id == _keptId,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            Positioned(
              left: 8,
              bottom: 8,
              child: MapAttribution(source: source),
            ),
          ],
        ),
      ),
    );
  }
}

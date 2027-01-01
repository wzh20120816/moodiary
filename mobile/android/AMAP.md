# Android AMap setup

Android uses the official AMap 3D SDK (`com.amap.api:3dmap-location-search`) for the map when the map source is **AMap**, an Android key is present, and the user has accepted the AMap privacy policy. Other platforms and every other map source keep using `flutter_map`. If the key is missing, or consent is declined, the existing Web map key path remains as the raster fallback.

The native view is registered by `moodiary_native` as `cn.yooss.moodiary/amap`. Markers remain Flutter widgets and are positioned from native camera projection events; circles and lines are drawn by AMap.

## Console keys

Create an **Android platform** key in the AMap console for each package name and signing certificate SHA1:

| Build | Package name | Signing certificate |
| --- | --- | --- |
| Production release | `cn.yooss.moodiary` | Your release keystore (`config` signing config) |
| Production debug | `cn.yooss.moodiary.debug` | Release keystore in CI; the local Android debug keystore otherwise |

The current release certificate SHA1 is `EE:E3:8D:77:51:2D:86:0C:60:81:3D:01:EC:BF:DC:17:2F:7D:8D:9E`. The CI debug build in `.github/workflows/android-debug.yml` uses the release signing secrets, so its `.debug` package also uses this SHA1. A local build without release signing uses the machine's debug keystore; verify it with `./gradlew :app:signingReport`.

Do **not** reuse the Web-service AMap key stored in the app's map settings; Android SDK keys are bound to the package name and certificate.

## Local configuration

Add these lines to `mobile/android/local.properties` (this file is ignored by git):

```properties
amap.android.key=YOUR_RELEASE_ANDROID_KEY
amap.android.debug.key=YOUR_DEBUG_ANDROID_KEY
```

`amap.android.debug.key` is optional and falls back to `amap.android.key`. The release key is used for release builds and the debug key for debug builds.

The same values can be supplied through the `AMAP_ANDROID_KEY` and `AMAP_ANDROID_DEBUG_KEY` environment variables; environment variables win.

## GitHub Actions

Add repository secrets named `AMAP_ANDROID_KEY` (production release key) and `AMAP_ANDROID_DEBUG_KEY` (debug key for `cn.yooss.moodiary.debug` signed with the release certificate). Both the release and debug workflows pass them to `flutter build` as environment variables, which Gradle writes into the manifest meta-data `com.amap.api.v2.apikey`. Never commit keys or put them in `local.properties` in a commit.

Both workflows verify that the built APK contains `lib/arm64-v8a/libAMapSDK_MAP_v11_3_300.so` and the `assets/map_assets/` files.

## Privacy

The SDK's privacy methods are called only after the user accepts the in-app AMap consent dialog, and never before an AMap map view is created. Users can turn the vector map off at any time under **Services → Map → AMap vector map**; that records a declined choice and removes future native map views. With the current setting, the raster fallback is used instead.

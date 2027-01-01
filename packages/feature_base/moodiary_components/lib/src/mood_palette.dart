import 'package:moodiary_i18n/moodiary_i18n.dart';
import 'package:moodiary_models/moodiary_models.dart';
import 'package:mui/mui.dart';

enum MoodPalette {
  classic(
    [
      0xFFD4382F,
      0xFFF0936B,
      0xFFD8D5CD,
      0xFF79C26A,
      0xFF2A9356,
      0xFFBF4D4D,
      0xFF5C6F8A,
      0xFFE0A72B,
      0xFF3E9AA3,
      0xFFD93696,
      0xFF7B4FC9,
    ],
    [
      0xFFEF5A50,
      0xFFF7B08F,
      0xFF66645F,
      0xFF8FD27F,
      0xFF34A35B,
      0xFFE5484D,
      0xFF8A9BB5,
      0xFFF0BE4F,
      0xFF5AC1C8,
      0xFFEC67A7,
      0xFF9A7CF0,
    ],
  ),
  blueOrange(
    [
      0xFF4467C4,
      0xFF89A8E2,
      0xFFD4D1C9,
      0xFFF2A13E,
      0xFFD45A1E,
      0xFFE69595,
      0xFF6B5D8E,
      0xFFECC94B,
      0xFF2E9B9A,
      0xFFC74A9A,
      0xFF6A63C7,
    ],
    [
      0xFF5F84DE,
      0xFFA3BDEE,
      0xFF6B6964,
      0xFFF4B35E,
      0xFFE06A2C,
      0xFFF2A0A0,
      0xFF8B7FB0,
      0xFFF2D06A,
      0xFF56B7B5,
      0xFFDC79B7,
      0xFF8F88E8,
    ],
  );

  const MoodPalette(this._light, this._dark);

  final List<int> _light;
  final List<int> _dark;

  static MoodPalette fromName(String? name) =>
      name == blueOrange.name ? blueOrange : classic;

  static MoodPalette of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MoodPaletteScope>()?.palette ??
      classic;

  Color color(DiaryMood mood, MuiColors colors) =>
      Color((colors.brightness == .dark ? _dark : _light)[mood.index]);

  Color onColor(DiaryMood mood, MuiColors colors) =>
      Color.lerp(color(mood, colors), const Color(0xFF000000), 0.76)!;

  // Black and white contrast equally at luminance 0.179.
  Color textColor(DiaryMood mood, MuiColors colors) {
    final fill = color(mood, colors);
    final foreground = MColors.readableOn(fill);
    return foreground == MColors.black
        ? Color.lerp(fill, foreground, 0.9)!
        : foreground;
  }

  String label(BuildContext context) => switch (this) {
    classic => context.l10n.app.moodPaletteClassic,
    blueOrange => context.l10n.app.moodPaletteBlueOrange,
  };
}

/// Notifies mood consumers even when a palette change leaves MuiThemeData equal.
class MoodPaletteScope extends InheritedTheme {
  const MoodPaletteScope({
    super.key,
    required this.palette,
    required super.child,
  });

  final MoodPalette palette;

  @override
  bool updateShouldNotify(MoodPaletteScope oldWidget) =>
      palette != oldWidget.palette;

  @override
  Widget wrap(BuildContext context, Widget child) =>
      MoodPaletteScope(palette: palette, child: child);
}

import 'dart:io';
import 'dart:ui';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// The app's look: Classic (solid navy), Frosted Glass (blurred bar and cards) or
/// Liquid Glass (floating glass capsules). Modelled on UrbanChat's two glass themes.
enum ThemeStyle { classic, frosted, liquid }

class GlassSettings {
  static const defaultHeaderOpacity = 0.55;
  static const defaultCardOpacity = 0.35;

  final ThemeStyle style;
  final double headerOpacity;
  final double cardOpacity;

  /// Preset id from [kGlassBackgrounds], or 'custom' (the user's own image at [customPath]).
  final String background;
  final String? customPath;

  const GlassSettings({
    this.style = ThemeStyle.classic,
    this.headerOpacity = defaultHeaderOpacity,
    this.cardOpacity = defaultCardOpacity,
    this.background = 'aurora',
    this.customPath,
  });

  bool get glass => style != ThemeStyle.classic;
  bool get liquid => style == ThemeStyle.liquid;

  GlassSettings copyWith({
    ThemeStyle? style,
    double? headerOpacity,
    double? cardOpacity,
    String? background,
    String? customPath,
  }) =>
      GlassSettings(
        style: style ?? this.style,
        headerOpacity: (headerOpacity ?? this.headerOpacity).clamp(0.0, 1.0).toDouble(),
        cardOpacity: (cardOpacity ?? this.cardOpacity).clamp(0.0, 1.0).toDouble(),
        background: background ?? this.background,
        customPath: customPath ?? this.customPath,
      );

  static GlassSettings fromStored({
    String? style,
    String? header,
    String? card,
    String? background,
    String? customPath,
  }) {
    final s = ThemeStyle.values.where((v) => v.name == style).firstOrNull ?? ThemeStyle.classic;
    final path = (customPath == null || customPath.isEmpty) ? null : customPath;
    var bg = 'aurora';
    if (background == 'custom' && path != null) {
      bg = 'custom';
    } else if (kGlassBackgrounds.any((b) => b.id == background)) {
      bg = background!;
    }
    return GlassSettings(
      style: s,
      headerOpacity: (double.tryParse(header ?? '') ?? defaultHeaderOpacity).clamp(0.0, 1.0).toDouble(),
      cardOpacity: (double.tryParse(card ?? '') ?? defaultCardOpacity).clamp(0.0, 1.0).toDouble(),
      background: bg,
      customPath: path,
    );
  }
}

const _storage = FlutterSecureStorage();
const _kStyle = 'theme_style';
const _kHeader = 'glass_header_opacity';
const _kCard = 'glass_card_opacity';
const _kBg = 'glass_background';
const _kBgPath = 'glass_background_path';

Future<GlassSettings> loadGlassSettings() async {
  try {
    return GlassSettings.fromStored(
      style: await _storage.read(key: _kStyle),
      header: await _storage.read(key: _kHeader),
      card: await _storage.read(key: _kCard),
      background: await _storage.read(key: _kBg),
      customPath: await _storage.read(key: _kBgPath),
    );
  } catch (_) {
    return const GlassSettings();
  }
}

class GlassNotifier extends StateNotifier<GlassSettings> {
  GlassNotifier(super.state);

  Future<void> setStyle(ThemeStyle s) async {
    state = state.copyWith(style: s);
    await save();
  }

  Future<void> setPreset(String id) async {
    state = state.copyWith(background: id);
    await save();
  }

  /// Copies the picked image into app storage (the picker's temp file can vanish) and selects it.
  Future<void> setCustomImage(String sourcePath) async {
    final dir = await getApplicationSupportDirectory();
    final dest = File('${dir.path}/glass_bg_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(sourcePath).copy(dest.path);
    final old = state.customPath;
    state = state.copyWith(background: 'custom', customPath: dest.path);
    await save();
    if (old != null && old != dest.path) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }

  void setHeaderOpacity(double v) => state = state.copyWith(headerOpacity: v);
  void setCardOpacity(double v) => state = state.copyWith(cardOpacity: v);

  Future<void> save() async {
    try {
      await _storage.write(key: _kStyle, value: state.style.name);
      await _storage.write(key: _kHeader, value: state.headerOpacity.toStringAsFixed(2));
      await _storage.write(key: _kCard, value: state.cardOpacity.toStringAsFixed(2));
      await _storage.write(key: _kBg, value: state.background);
      await _storage.write(key: _kBgPath, value: state.customPath ?? '');
    } catch (_) {}
  }
}

/// Overridden in main() with the stored settings so the first frame already has the right look.
final glassInitialProvider = Provider<GlassSettings>((_) => const GlassSettings());
final glassProvider =
    StateNotifierProvider<GlassNotifier, GlassSettings>((ref) => GlassNotifier(ref.watch(glassInitialProvider)));

/// Height the glass themes keep for the top of the screen. The app runs immersive (no status bar), but a
/// camera cut-out still reports a tall top inset, which pushed the header down; this trims it.
const double kGlassTopInset = 8;

MediaQueryData trimTopInset(MediaQueryData mq, double max) => mq.copyWith(
      padding: mq.padding.copyWith(top: mq.padding.top > max ? max : mq.padding.top),
      viewPadding: mq.viewPadding.copyWith(top: mq.viewPadding.top > max ? max : mq.viewPadding.top),
    );

/// The frosted header pane: slate at the header opacity, a soft white sheen, blur 18. Shared by the header
/// bar and the add button so the two always look the same and follow the same slider.
const frostedBlurSigma = 18.0;

/// The side menu is large and slides in, so its blur is lighter than the header's (less to compute per frame).
const frostedDrawerBlurSigma = 10.0;

BoxDecoration frostedPaneDecoration(double headerOpacity, {Border? border, BorderRadius? radius}) => BoxDecoration(
      borderRadius: radius,
      color: const Color(0xFF1E293B).withOpacity(0.12 + 0.88 * headerOpacity),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white.withOpacity(0.14), Colors.white.withOpacity(0.03)],
      ),
      border: border,
    );

/// Top inset for the app. Some phones hide the status bar for the app (the camera cut-out then still
/// reports a tall inset that would push the header down); others show it and the header must sit below.
/// [statusBarDp] is the real, visible status bar height measured natively: null = not measured yet
/// (keep the system value), 0 = hidden (trim to [kGlassTopInset]), > 0 = visible (keep the system value).
MediaQueryData shellInset(MediaQueryData mq, double? statusBarDp) =>
    statusBarDp == 0 ? trimTopInset(mq, kGlassTopInset) : mq;

/// Wraps every screen with [shellInset], and in the glass themes paints the backdrop behind the transparent screens.
TransitionBuilder appShellBuilder(GlassSettings glass, {double? statusBarDp}) => (context, child) {
      final body = child ?? const SizedBox.shrink();
      return MediaQuery(
        data: shellInset(MediaQuery.of(context), statusBarDp),
        child: glass.glass
            ? Stack(fit: StackFit.expand, children: [
                GlassBackdrop(background: glass.background, customPath: glass.customPath),
                body,
              ])
            : body,
      );
    };

/// Height in dp of the status bar when it is really shown (0 when hidden), null until measured.
final statusBarHeightProvider = StateProvider<double?>((_) => null);

const _systemChannel = MethodChannel('prinotes/system');

/// Asks Android for the visible status bar height; null if it cannot be measured.
Future<double?> readStatusBarHeight() async {
  try {
    return await _systemChannel.invokeMethod<double>('statusBarHeight');
  } catch (_) {
    return null;
  }
}

// ── Backdrop ────────────────────────────────────────────────────────────────

/// How a built-in backdrop is drawn over its gradient.
enum BackdropKind { blobs, dots, glowDots, bokeh, rain, city }

/// A built-in backdrop: a dark two-stop gradient with three colours drawn over it ([kind] says how:
/// soft blobs, a dot grid, lights...). The colours also set the card colour ([presetTone]).
class GlassBackgroundPreset {
  final String id;
  final String name;
  final Color top;
  final Color bottom;
  final List<Color> blobs; // the three colours; for blobs: top-left, right, bottom-left
  /// The group it is listed under in the background gallery.
  final String group;
  final BackdropKind kind;
  const GlassBackgroundPreset(this.id, this.name, this.top, this.bottom, this.blobs,
      {this.group = 'Colour', this.kind = BackdropKind.blobs});
}

/// The groups of the background gallery, in order; 'Your photo' holds the user's own image.
const kBackgroundGroups = ['Colour', 'Pattern', 'Lights', 'Your photo'];

const kGlassBackgrounds = <GlassBackgroundPreset>[
  GlassBackgroundPreset('aurora', 'Aurora', Color(0xFF0F172A), Color(0xFF14123A),
      [Color(0xFF2563EB), Color(0xFF7C3AED), Color(0xFFF59E0B)]),
  GlassBackgroundPreset('sunset', 'Sunset', Color(0xFF1A0F1F), Color(0xFF2A1118),
      [Color(0xFFE11D48), Color(0xFFF97316), Color(0xFF9333EA)]),
  GlassBackgroundPreset('forest', 'Forest', Color(0xFF0B1A14), Color(0xFF0E1F1F),
      [Color(0xFF10B981), Color(0xFF0D9488), Color(0xFFA3E635)]),
  GlassBackgroundPreset('ocean', 'Ocean', Color(0xFF07182A), Color(0xFF081F33),
      [Color(0xFF0EA5E9), Color(0xFF06B6D4), Color(0xFF3B82F6)]),
  GlassBackgroundPreset('rose', 'Rose', Color(0xFF1C1020), Color(0xFF220F26),
      [Color(0xFFEC4899), Color(0xFFA855F7), Color(0xFFFB7185)]),
  GlassBackgroundPreset('ember', 'Ember', Color(0xFF1A1208), Color(0xFF1F0F0A),
      [Color(0xFFF59E0B), Color(0xFFEF4444), Color(0xFFEAB308)]),
  GlassBackgroundPreset('graphite', 'Graphite', Color(0xFF0F1115), Color(0xFF15171C),
      [Color(0xFF64748B), Color(0xFF475569), Color(0xFF94A3B8)]),
  GlassBackgroundPreset('midnight', 'Midnight', Color(0xFF0A0F24), Color(0xFF101A3A),
      [Color(0xFF3B82F6), Color(0xFF6366F1), Color(0xFF22D3EE)]),
  GlassBackgroundPreset('lavender', 'Lavender', Color(0xFF16122A), Color(0xFF1E1638),
      [Color(0xFFA78BFA), Color(0xFFF0ABFC), Color(0xFF818CF8)]),
  GlassBackgroundPreset('coffee', 'Coffee', Color(0xFF1A120C), Color(0xFF22170F),
      [Color(0xFFB45309), Color(0xFFD97706), Color(0xFF78350F)]),
  GlassBackgroundPreset('dotgrid', 'Dot grid', Color(0xFF111827), Color(0xFF1F2937),
      [Color(0xFFE2E8F0), Color(0xFF94A3B8), Color(0xFF64748B)],
      group: 'Pattern', kind: BackdropKind.dots),
  GlassBackgroundPreset('glowdots', 'Glowing dots', Color(0xFF0B1220), Color(0xFF0B1220),
      [Color(0xFF7DD3FC), Color(0xFF1E3A5F), Color(0xFF38BDF8)],
      group: 'Pattern', kind: BackdropKind.glowDots),
  GlassBackgroundPreset('bokeh', 'Bokeh', Color(0xFF120D0A), Color(0xFF120D0A),
      [Color(0xFFF59E0B), Color(0xFFFBBF24), Color(0xFFFB923C)],
      group: 'Lights', kind: BackdropKind.bokeh),
  GlassBackgroundPreset('bluebokeh', 'Blue bokeh', Color(0xFF070D1A), Color(0xFF070D1A),
      [Color(0xFF3B82F6), Color(0xFF60A5FA), Color(0xFF22D3EE)],
      group: 'Lights', kind: BackdropKind.bokeh),
  GlassBackgroundPreset('rain', 'Rain on glass', Color(0xFF111827), Color(0xFF1E293B),
      [Color(0xFFCBD5E1), Color(0xFF94A3B8), Color(0xFF64748B)],
      group: 'Lights', kind: BackdropKind.rain),
  GlassBackgroundPreset('city', 'City lights', Color(0xFF0B0F1E), Color(0xFF1A1426),
      [Color(0xFFFBBF24), Color(0xFFF472B6), Color(0xFF60A5FA)],
      group: 'Lights', kind: BackdropKind.city),
];

/// Draws the non-blob backdrops. A fixed seed keeps the same picture on every frame and every start.
class _BackdropPainter extends CustomPainter {
  final GlassBackgroundPreset p;
  _BackdropPainter(this.p);

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(p.id.hashCode);
    final paint = Paint();
    switch (p.kind) {
      case BackdropKind.blobs:
        return;
      case BackdropKind.dots:
      case BackdropKind.glowDots:
        final glow = p.kind == BackdropKind.glowDots;
        final centre = Offset(size.width * 0.3, size.height * 0.25);
        if (glow) {
          canvas.drawRect(
              Offset.zero & size,
              Paint()
                ..shader = RadialGradient(
                  center: const Alignment(-0.4, -0.5),
                  radius: 0.9,
                  colors: [p.blobs[1], p.blobs[1].withOpacity(0)],
                ).createShader(Offset.zero & size));
        }
        const gap = 22.0;
        for (var y = gap / 2; y < size.height; y += gap) {
          for (var x = gap / 2; x < size.width; x += gap) {
            final a = glow ? (0.8 - (Offset(x, y) - centre).distance / (size.shortestSide * 1.1)).clamp(0.12, 0.8) : 0.22;
            canvas.drawCircle(Offset(x, y), 1.8, paint..color = p.blobs[0].withOpacity(a.toDouble()));
          }
        }
      case BackdropKind.bokeh:
        paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
        for (var i = 0; i < 18; i++) {
          final r = size.shortestSide * (0.04 + rnd.nextDouble() * 0.11);
          paint.color = p.blobs[i % 3].withOpacity(0.12 + rnd.nextDouble() * 0.25);
          canvas.drawCircle(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height), r, paint);
        }
      case BackdropKind.rain:
        for (var i = 0; i < 90; i++) {
          final o = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
          final r = 2 + rnd.nextDouble() * 5;
          canvas.drawOval(Rect.fromCenter(center: o, width: r * 2, height: r * 2.6),
              paint..color = p.blobs[0].withOpacity(0.10 + rnd.nextDouble() * 0.14));
          if (rnd.nextDouble() > 0.6) {
            canvas.drawLine(o, o.translate(0, 20 + rnd.nextDouble() * 60),
                Paint()
                  ..color = p.blobs[0].withOpacity(0.10)
                  ..strokeWidth = 1.5);
          }
        }
      case BackdropKind.city:
        final lights = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
        for (var i = 0; i < 30; i++) {
          lights.color = p.blobs[i % 3].withOpacity(0.15 + rnd.nextDouble() * 0.25);
          canvas.drawCircle(
              Offset(rnd.nextDouble() * size.width, size.height * (0.55 + rnd.nextDouble() * 0.45)),
              size.shortestSide * (0.015 + rnd.nextDouble() * 0.05),
              lights);
        }
        final house = Paint()..color = const Color(0xE605070F);
        var x = 0.0;
        while (x < size.width) {
          final w = size.width * (0.06 + rnd.nextDouble() * 0.1);
          final h = size.height * (0.15 + rnd.nextDouble() * 0.3);
          canvas.drawRect(Rect.fromLTWH(x, size.height - h, w, h), house);
          x += w;
        }
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.p.id != p.id;
}

// ── Card colour from the background ─────────────────────────────────────────

/// A dark card colour in the hue of [c]: the cards follow the backdrop but stay dark enough for white text.
Color toneFrom(Color c) {
  final h = HSLColor.fromColor(c);
  return h.withSaturation(h.saturation.clamp(0.0, 0.45).toDouble()).withLightness(0.17).toColor();
}

/// The card colour for a built-in background: its colour blobs mixed, made dark.
Color presetTone(GlassBackgroundPreset p) {
  double avg(double Function(Color) f) => p.blobs.map(f).reduce((a, b) => a + b) / p.blobs.length;
  return toneFrom(Color.from(alpha: 1, red: avg((c) => c.r), green: avg((c) => c.g), blue: avg((c) => c.b)));
}

/// The card colour for the user's own photo: its average colour, made dark. Null if it cannot be read.
Future<Color?> imageTone(String path) async {
  try {
    final codec = await ui.instantiateImageCodec(await File(path).readAsBytes(), targetWidth: 16, targetHeight: 16);
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (data == null) return null;
    var r = 0, g = 0, b = 0, n = 0;
    for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
      r += data.getUint8(i);
      g += data.getUint8(i + 1);
      b += data.getUint8(i + 2);
      n++;
    }
    if (n == 0) return null;
    return toneFrom(Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n));
  } catch (_) {
    return null;
  }
}

/// The base colour of the glass cards, following the chosen background.
final backdropToneProvider = FutureProvider<Color>((ref) async {
  final (bg, path) = ref.watch(glassProvider.select((s) => (s.background, s.customPath)));
  if (bg == 'custom' && path != null) {
    final t = await imageTone(path);
    if (t != null) return t;
  }
  return presetTone(kGlassBackgrounds.where((b) => b.id == bg).firstOrNull ?? kGlassBackgrounds.first);
});

/// Backdrop behind every screen in the glass themes, so there is something for the glass to blur.
/// [background] is a preset id, or 'custom' with the image at [customPath].
class GlassBackdrop extends StatelessWidget {
  final String background;
  final String? customPath;
  const GlassBackdrop({super.key, this.background = 'aurora', this.customPath});

  static Widget blob(Alignment a, Color c, double size, double alpha) => Align(
        alignment: a,
        child: IgnorePointer(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [c.withOpacity(alpha), c.withOpacity(0)]),
            ),
          ),
        ),
      );

  /// The preset as a widget, also used for the small previews in Settings.
  static Widget preset(GlassBackgroundPreset p, {double scale = 1}) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.top, p.bottom]),
        ),
        child: p.kind == BackdropKind.blobs
            ? Stack(fit: StackFit.expand, children: [
                blob(const Alignment(-1.2, -0.95), p.blobs[0], 520 * scale, 0.75),
                blob(const Alignment(1.3, 0.05), p.blobs[1], 480 * scale, 0.65),
                blob(const Alignment(-0.7, 1.15), p.blobs[2], 440 * scale, 0.45),
              ])
            : RepaintBoundary(child: CustomPaint(painter: _BackdropPainter(p), size: Size.infinite)),
      );

  @override
  Widget build(BuildContext context) {
    if (background == 'custom' && customPath != null) {
      return Stack(fit: StackFit.expand, children: [
        Image.file(
          File(customPath!),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => preset(kGlassBackgrounds.first),
        ),
        // Keeps text readable on bright photos.
        const ColoredBox(color: Color(0x59000000)),
      ]);
    }
    final p = kGlassBackgrounds.where((b) => b.id == background).firstOrNull ?? kGlassBackgrounds.first;
    return preset(p);
  }
}

/// Settings shows the glass sliders as transparency (0% = solid); the settings keep storing opacity.
int transparencyPercent(double opacity) => ((1 - opacity) * 100).round();
double opacityFromTransparency(double transparency) => (1 - transparency).clamp(0.0, 1.0).toDouble();

/// The frosted veil over every glass card: a milky haze, brighter at the top-left. It makes a card read
/// as frosted glass on any background, also plain ones or fine patterns that the blur melts away.
final kFrostVeil = [Colors.white.withOpacity(0.17), Colors.white.withOpacity(0.07), Colors.white.withOpacity(0.05)];

// ── Glass surface ───────────────────────────────────────────────────────────

/// A pane of glass over the backdrop. Returns [child] untouched in the Classic theme, so callers
/// can wrap unconditionally. [tint] colours the glass (for a coloured note); [opacity] overrides
/// the card opacity from Settings.
class GlassPanel extends ConsumerWidget {
  final Widget child;
  final double radius;
  final double? opacity;
  final Color? tint;
  final bool header;
  final EdgeInsetsGeometry? padding;
  final Color? borderColor;

  /// Blur what is behind the panel. Every blur needs its own offscreen buffer, so lists of cards turn it
  /// off and are wrapped in a [BackdropGroup] instead, which blurs all of them in one shared pass.
  final bool blur;

  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 14,
    this.opacity,
    this.tint,
    this.header = false,
    this.padding,
    this.borderColor,
    this.blur = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(glassProvider);
    if (!s.glass) return child;
    // Cards in a list sit in a [BackdropGroup]: all of them share one blur pass, so the list gets the
    // frosted haze without the cost of a separate blur per card.
    final group = blur ? null : BackdropGroup.of(context);
    Widget blurred(double sigma, Widget c) {
      final filter = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
      if (blur) return BackdropFilter(filter: filter, child: c);
      if (group != null) return BackdropFilter.grouped(filter: filter, child: c);
      return c;
    }
    final r = BorderRadius.circular(radius);
    final op = opacity ?? (header ? s.headerOpacity : s.cardOpacity);

    // The card's own colour: slate, or slate tinted by the note's colour. At opacity 1 (0% transparency in
    // Settings) it is solid; a tinted card keeps a little colour even when fully see-through.
    // Untinted cards follow the background's colour; a note's own colour is kept as it is.
    final tone = ref.watch(backdropToneProvider).valueOrNull ??
        presetTone(kGlassBackgrounds.where((b) => b.id == s.background).firstOrNull ?? kGlassBackgrounds.first);
    final solid = tint == null ? tone : Color.alphaBlend(tint!.withOpacity(0.35), const Color(0xFF1E293B));
    final fill = solid.withOpacity(tint == null ? op : op.clamp(0.15, 1.0).toDouble());

    // The veil: white, or the note's own colour for a coloured note.
    final veil = tint == null ? kFrostVeil : [tint!.withOpacity(0.30), tint!.withOpacity(0.12), tint!.withOpacity(0.08)];
    Widget pane(Color border) => Container(
          decoration: BoxDecoration(borderRadius: r, color: fill),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, 0.45, 1],
                colors: veil,
              ),
              border: Border.all(color: borderColor ?? border),
            ),
            // a thin light line along the top edge, like light catching the glass
            foregroundDecoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.03],
                colors: [Colors.white.withOpacity(0.35), Colors.white.withOpacity(0)],
              ),
            ),
            child: child,
          ),
        );

    if (s.liquid) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: const [BoxShadow(color: Color(0x47050A1E), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: ClipRRect(borderRadius: r, child: blurred(12, pane(Colors.white.withOpacity(0.28)))),
      );
    }

    return ClipRRect(borderRadius: r, child: blurred(14, pane(Colors.white.withOpacity(0.28))));
  }
}

/// The round + button: a normal FAB in Classic, a pane of glass in the glass themes.
class GlassFab extends ConsumerWidget {
  final VoidCallback onPressed;
  final IconData icon;
  const GlassFab({super.key, required this.onPressed, this.icon = Icons.add});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(glassProvider);
    if (!s.glass) return FloatingActionButton(onPressed: onPressed, child: Icon(icon));
    final inkwell = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(width: 56, height: 56, child: Icon(icon, color: Colors.white)),
      ),
    );
    if (s.liquid) return GlassPanel(radius: 28, header: true, child: inkwell);
    // Frosted: the very same pane as the header bar.
    final r = BorderRadius.circular(18);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: frostedBlurSigma, sigmaY: frostedBlurSigma),
        child: DecoratedBox(
          decoration: frostedPaneDecoration(s.headerOpacity, radius: r, border: Border.all(color: Colors.white.withOpacity(0.28))),
          child: inkwell,
        ),
      ),
    );
  }
}

/// Body of a Drawer. Classic: a normal solid drawer. Frosted: the same frosted pane as the header bar,
/// at the header opacity. Liquid: a floating glass panel with a gap around it, like the header capsule.
class GlassDrawerBody extends ConsumerWidget {
  final Widget child;
  const GlassDrawerBody({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(glassProvider);
    if (!s.glass) return child;
    if (s.liquid) {
      final top = MediaQuery.paddingOf(context).top;
      return Padding(
        padding: EdgeInsets.fromLTRB(8, top + 8, 0, 8),
        child: GlassPanel(radius: 28, header: true, child: ClipRRect(borderRadius: BorderRadius.circular(28), child: child)),
      );
    }
    return ClipRRect(
      borderRadius: const BorderRadius.horizontal(right: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: frostedDrawerBlurSigma, sigmaY: frostedDrawerBlurSigma),
        child: DecoratedBox(
          decoration: frostedPaneDecoration(
            s.headerOpacity,
            border: Border(right: BorderSide(color: Colors.white.withOpacity(0.28))),
          ),
          // The menu's own content is drawn once and reused while the pane slides in.
          child: RepaintBoundary(child: child),
        ),
      ),
    );
  }
}

/// Top of a drawer: the standard blue account header in Classic, a see-through one in the glass themes
/// (avatar, name and server on the glass, with a thin divider), so the drawer looks like one pane.
class DrawerAccountHeader extends ConsumerWidget {
  final String name;
  final String subtitle;
  final IconData icon;
  const DrawerAccountHeader({super.key, required this.name, required this.subtitle, required this.icon});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(glassProvider);
    if (!s.glass) {
      return UserAccountsDrawerHeader(
        accountName: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        accountEmail: Text(subtitle),
        currentAccountPicture: CircleAvatar(backgroundColor: Colors.white, child: Icon(icon, color: const Color(0xFF2563EB), size: 32)),
        decoration: const BoxDecoration(color: Color(0xFF2563EB)),
      );
    }
    return Container(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 16, 16, 14),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white.withOpacity(0.18)))),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.14),
            border: Border.all(color: Colors.white.withOpacity(0.28)),
          ),
          child: Icon(icon, color: Colors.white, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ]),
        ),
      ]),
    );
  }
}

class GlassMenuItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  const GlassMenuItem(this.value, this.label, {this.icon});
}

/// The "more" menu. Classic keeps the normal popup; the glass themes open a rounded pane of glass
/// with a light bezel, anchored under the button.
class GlassMenuButton<T> extends ConsumerWidget {
  final List<GlassMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  const GlassMenuButton({super.key, required this.items, required this.onSelected});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(glassProvider);
    if (!s.glass) {
      return PopupMenuButton<T>(
        onSelected: onSelected,
        itemBuilder: (_) => [for (final i in items) PopupMenuItem<T>(value: i.value, child: Text(i.label))],
      );
    }
    return Builder(
      builder: (ctx) => IconButton(
        icon: const Icon(Icons.more_vert),
        tooltip: 'More',
        onPressed: () => _open(ctx, s),
      ),
    );
  }

  Future<void> _open(BuildContext context, GlassSettings s) async {
    final box = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final right = overlay.size.width - (topLeft.dx + box.size.width);
    final picked = await showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close menu',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (ctx, _, __) => Stack(children: [
        Positioned(
          top: topLeft.dy + box.size.height - 6,
          right: right + 4,
          child: Material(
            type: MaterialType.transparency,
            child: GlassPanel(
              radius: 20,
              opacity: 0.72,
              borderColor: Colors.white.withOpacity(0.38),
              child: IntrinsicWidth(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 190),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final i in items)
                      InkWell(
                        onTap: () => Navigator.of(ctx).pop(i.value),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                          child: Row(children: [
                            if (i.icon != null) ...[Icon(i.icon, size: 20), const SizedBox(width: 12)],
                            Text(i.label, style: const TextStyle(fontSize: 16)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
      transitionBuilder: (ctx, anim, _, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
          alignment: Alignment.topRight,
          child: child,
        ),
      ),
    );
    if (picked != null) onSelected(picked);
  }
}

// ── Header ──────────────────────────────────────────────────────────────────

/// The screen header in the chosen theme. Classic is the normal AppBar, Frosted is a full-width blurred
/// bar, Liquid is a floating glass capsule. The caller passes the settings (it already watches them)
/// because the height depends on the theme.
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final GlassSettings settings;
  final Widget? title;
  final Widget? leading;
  final List<Widget> actions;
  final bool automaticallyImplyLeading;
  final double titleSpacing;

  const GlassAppBar({
    super.key,
    required this.settings,
    this.title,
    this.leading,
    this.actions = const [],
    this.automaticallyImplyLeading = true,
    this.titleSpacing = NavigationToolbar.kMiddleSpacing,
  });

  /// Height of the capsule header including its margins.
  static const _liquidHeight = 52.0;

  @override
  Size get preferredSize => Size.fromHeight(settings.liquid ? _liquidHeight : kToolbarHeight);

  /// Space a scrollable body needs at its top when it runs behind a glass header.
  static double bodyTopInset(BuildContext context, GlassSettings s) =>
      s.glass ? MediaQuery.paddingOf(context).top + (s.liquid ? _liquidHeight : kToolbarHeight) : 0;

  Widget? _implicitLeading(BuildContext context) {
    if (leading != null || !automaticallyImplyLeading) return leading;
    final scaffold = Scaffold.maybeOf(context);
    if (scaffold != null && scaffold.hasDrawer) {
      return IconButton(icon: const Icon(Icons.menu), onPressed: scaffold.openDrawer);
    }
    if (ModalRoute.of(context)?.canPop ?? false) return const BackButton();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    switch (settings.style) {
      case ThemeStyle.classic:
        return AppBar(
          title: title,
          leading: leading,
          actions: actions,
          automaticallyImplyLeading: automaticallyImplyLeading,
          titleSpacing: titleSpacing,
        );
      case ThemeStyle.frosted:
        return AppBar(
          title: title,
          leading: leading,
          actions: actions,
          automaticallyImplyLeading: automaticallyImplyLeading,
          titleSpacing: titleSpacing,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          flexibleSpace: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: frostedBlurSigma, sigmaY: frostedBlurSigma),
              child: DecoratedBox(
                decoration: frostedPaneDecoration(
                  settings.headerOpacity,
                  border: Border(bottom: BorderSide(color: Colors.white.withOpacity(0.28))),
                ),
                // The AppBar gives its background loose constraints; without a child that fills them this
                // pane collapses to zero height and draws nothing.
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
      case ThemeStyle.liquid:
        final lead = _implicitLeading(context);
        final titleStyle = Theme.of(context).appBarTheme.titleTextStyle ??
            const TextStyle(fontSize: 18, fontWeight: FontWeight.w600);
        return SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
            child: GlassPanel(
              radius: 28,
              header: true,
              child: Material(
                type: MaterialType.transparency,
                child: SizedBox(
                  height: 48,
                  child: Row(children: [
                    if (lead != null) lead else SizedBox(width: titleSpacing),
                    Expanded(
                      child: DefaultTextStyle(
                        style: titleStyle,
                        overflow: TextOverflow.ellipsis,
                        child: title ?? const SizedBox.shrink(),
                      ),
                    ),
                    ...actions,
                    const SizedBox(width: 4),
                  ]),
                ),
              ),
            ),
          ),
        );
    }
  }
}

// ── Search in the header ────────────────────────────────────────────────────

/// Header content: the title, a search icon and the [actions] at the right. Tapping the search icon slides
/// the title away while the field grows from the icon, leftwards to the start of the header and rightwards
/// over the action icons, so the icon ends up at the start of a full-width field.
class HeaderSearch extends StatefulWidget {
  final Widget title;
  final List<Widget> actions;
  final bool open;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final ValueChanged<String> onChanged;
  final String hint;

  const HeaderSearch({
    super.key,
    required this.title,
    this.actions = const [],
    required this.open,
    required this.controller,
    required this.focusNode,
    required this.onOpen,
    required this.onClose,
    required this.onChanged,
    this.hint = 'Search notes',
  });

  @override
  State<HeaderSearch> createState() => _HeaderSearchState();
}

class _HeaderSearchState extends State<HeaderSearch> {
  static const _iconSize = 44.0;
  final _trailKey = GlobalKey();
  double _trailW = 0;
  // Off until the actions have been measured, so the icon is placed beside them at once instead of
  // gliding in from the right edge when the screen first appears.
  bool _animate = false;

  @override
  void didUpdateWidget(HeaderSearch old) {
    super.didUpdateWidget(old);
    if (!old.open && widget.open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) widget.focusNode.requestFocus();
      });
    }
  }

  void _close() {
    widget.controller.clear();
    widget.onChanged('');
    widget.focusNode.unfocus();
    widget.onClose();
  }

  /// The closed icon sits just left of the actions, so the field needs to know how wide they are.
  void _measureActions() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _trailKey.currentContext?.findRenderObject() as RenderBox?;
      final w = (box != null && box.hasSize) ? box.size.width : 0.0;
      if ((w - _trailW).abs() > 0.5) setState(() => _trailW = w);
      if (!_animate) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _animate = true);
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.open;
    // Opaque, so the icons under the open field do not show through it.
    final fieldFill = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF273650) : const Color(0xFFE2E8F0);
    _measureActions();
    return LayoutBuilder(builder: (context, c) {
      final full = c.maxWidth.isFinite ? c.maxWidth : 240.0;
      // Fill the slot: an AppBar title slot gives a loose width, and a Stack of one small child would
      // otherwise shrink to the icon and put the title underneath it.
      return SizedBox(
        width: full,
        height: 48,
        child: Stack(clipBehavior: Clip.none, children: [
          Row(children: [
            Expanded(
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                offset: open ? const Offset(-0.12, 0) : Offset.zero,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: open ? 0 : 1,
                  child: Align(alignment: Alignment.centerLeft, child: widget.title),
                ),
              ),
            ),
            const SizedBox(width: _iconSize),
            Row(key: _trailKey, mainAxisSize: MainAxisSize.min, children: widget.actions),
          ]),
          AnimatedPositioned(
            duration: _animate ? const Duration(milliseconds: 420) : Duration.zero,
            curve: const Cubic(0.2, 0.85, 0.2, 1),
            top: 4,
            height: 40,
            right: open ? 4 : _trailW,
            width: open ? (full - 8).clamp(_iconSize, double.infinity) : _iconSize,
            child: Container(
              key: const ValueKey('header-search-field'),
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                color: open ? fieldFill : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: LayoutBuilder(builder: (context, box) {
                final w = box.maxWidth;
                return Stack(children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    width: _iconSize,
                    height: 40,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: 'Search',
                      icon: const Icon(Icons.search),
                      onPressed: open ? () => widget.focusNode.requestFocus() : widget.onOpen,
                    ),
                  ),
                  if (open) ...[
                    Positioned(
                      left: _iconSize,
                      top: 0,
                      bottom: 0,
                      width: (w - _iconSize * 2).clamp(0.0, double.infinity),
                      child: Center(child: TextField(
                        controller: widget.controller,
                        focusNode: widget.focusNode,
                        textInputAction: TextInputAction.search,
                        textAlignVertical: TextAlignVertical.center,
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          hintText: widget.hint,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: widget.onChanged,
                      )),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      width: _iconSize,
                      height: 40,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: 'Close search',
                        icon: const Icon(Icons.close),
                        onPressed: _close,
                      ),
                    ),
                  ],
                ]);
              }),
            ),
          ),
        ]),
      );
    });
  }
}

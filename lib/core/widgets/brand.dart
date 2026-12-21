import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tindify_tokens.dart';

const _markAsset = 'assets/branding/logo/tindify-mark.svg';
const _markInverseAsset = 'assets/branding/logo/tindify-mark-inverse.svg';
const _markSplashAsset = 'assets/branding/logo/tindify-mark-splash.svg';

/// The Tindify store mark. Use [inverse] on navy backgrounds, where the navy
/// outline of the standard mark would disappear.
class TindifyMark extends StatelessWidget {
  const TindifyMark({super.key, this.size = 48, this.inverse = false});

  final double size;
  final bool inverse;

  @override
  Widget build(BuildContext context) {
    // On a dark theme every surface is dark, so the light-outline mark is
    // the one that stays visible.
    final useInverse =
        inverse || TindifyColors.palette.brightness == Brightness.dark;
    return SvgPicture.asset(
      useInverse ? _markInverseAsset : _markAsset,
      width: size,
      height: size,
      semanticsLabel: 'Tindify',
    );
  }
}

/// Mark + "Tindify" wordmark, optionally with the tagline. The wordmark is set
/// in Inter rather than loaded from the SVG wordmark, whose `<text>` elements
/// depend on fonts the SVG renderer cannot load.
class TindifyLogo extends StatelessWidget {
  const TindifyLogo({
    super.key,
    this.markSize = 40,
    this.onDark = false,
    this.tagline,
    this.direction = Axis.horizontal,
  });

  final double markSize;
  final bool onDark;
  final String? tagline;
  final Axis direction;

  @override
  Widget build(BuildContext context) {
    final textColor = onDark ? Colors.white : TindifyColors.navy;
    final wordStyle = TextStyle(
      fontSize: markSize * 0.8,
      fontWeight: FontWeight.w700,
      color: textColor,
      height: 1.1,
      letterSpacing: -0.5,
    );
    final words = Column(
      crossAxisAlignment: direction == Axis.horizontal
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Tindify', style: wordStyle),
        if (tagline != null)
          Text(
            tagline!,
            style: TextStyle(
              fontSize: (markSize * 0.32).clamp(12, 20).toDouble(),
              color: onDark
                  ? Colors.white.withValues(alpha: 0.85)
                  : TindifyColors.textSecondary,
            ),
          ),
      ],
    );
    final mark = TindifyMark(size: markSize, inverse: onDark);
    return Semantics(
      label: tagline == null ? 'Tindify' : 'Tindify. $tagline',
      container: true,
      child: ExcludeSemantics(
        child: direction == Axis.horizontal
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  mark,
                  const SizedBox(width: Spacing.sm),
                  words,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  mark,
                  const SizedBox(height: Spacing.md),
                  words,
                ],
              ),
      ),
    );
  }
}

/// Navy header panel with a teal wave accent along its bottom edge, as in the
/// Utang and dashboard mockups. Content sits inside a SafeArea. With [lip],
/// the page's background rises into the panel's bottom edge as a rounded
/// sheet, the way the board's content panels overlap the header.
class BrandHeaderPanel extends StatelessWidget {
  const BrandHeaderPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(
      Spacing.md,
      Spacing.xs,
      Spacing.md,
      Spacing.lg,
    ),
    this.lip = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final bool lip;

  @override
  Widget build(BuildContext context) {
    final lipColor = lip ? Theme.of(context).scaffoldBackgroundColor : null;
    return CustomPaint(
      painter: BrandHeaderPainter(lipColor: lipColor),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: lip
              ? padding.copyWith(bottom: padding.bottom + BrandAppBar.lip)
              : padding,
          child: child,
        ),
      ),
    );
  }
}

/// App bar in the brand board's style: petrol-navy gradient with a teal wave
/// rising on the right, a centred title, and the page sheet's rounded top
/// edge tucked into its bottom.
class BrandAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BrandAppBar({
    super.key,
    required this.title,
    this.actions,
    this.bottom,
    this.leading,
  });

  final Widget title;

  /// Replaces the default back button, e.g. with a close button.
  final Widget? leading;
  final List<Widget>? actions;

  /// Optional strip under the title row, such as a TabBar; the sheet edge
  /// sits below it.
  final PreferredSizeWidget? bottom;

  /// Height of the rounded sheet edge drawn into the bar's bottom.
  static const lip = 18.0;

  @override
  Size get preferredSize => Size.fromHeight(
    kToolbarHeight + lip + (bottom?.preferredSize.height ?? 0),
  );

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: leading,
      title: title,
      actions: actions,
      backgroundColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      flexibleSpace: CustomPaint(
        painter: BrandHeaderPainter(
          lipColor: Theme.of(context).scaffoldBackgroundColor,
        ),
        child: const SizedBox.expand(),
      ),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(
          lip + (bottom?.preferredSize.height ?? 0),
        ),
        child: Column(
          children: [
            if (bottom != null)
              TabBarTheme(
                data: const TabBarThemeData(
                  labelColor: Colors.white,
                  unselectedLabelColor: Color(0xCCFFFFFF),
                  indicatorColor: TindifyColors.tealAccent,
                  dividerColor: Colors.transparent,
                ),
                child: bottom!,
              ),
            const SizedBox(height: lip),
          ],
        ),
      ),
    );
  }
}

/// Paints the header field: gradient, two teal wave layers rising toward the
/// right edge, and optionally the page sheet's rounded top edge.
class BrandHeaderPainter extends CustomPainter {
  const BrandHeaderPainter({this.lipColor});

  final Color? lipColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lipH = lipColor == null ? 0.0 : BrandAppBar.lip;
    final base = h - lipH;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = TindifyGradients.header.createShader(Offset.zero & size),
    );
    final back = Path()
      ..moveTo(w * 0.38, base + 2)
      ..cubicTo(w * 0.62, base - 4, w * 0.78, base - 30, w, base - 52)
      ..lineTo(w, h)
      ..lineTo(w * 0.38, h)
      ..close();
    canvas.drawPath(
      back,
      Paint()..color = TindifyColors.teal.withValues(alpha: 0.16),
    );
    final front = Path()
      ..moveTo(w * 0.58, base + 2)
      ..cubicTo(w * 0.76, base - 2, w * 0.88, base - 14, w, base - 30)
      ..lineTo(w, h)
      ..lineTo(w * 0.58, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = LinearGradient(
          colors: [
            TindifyColors.teal.withValues(alpha: 0.18),
            TindifyColors.teal.withValues(alpha: 0.42),
          ],
        ).createShader(Rect.fromLTWH(w * 0.58, base - 30, w * 0.42, 32)),
    );
    if (lipColor != null) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, base, w, lipH + 1),
          topLeft: const Radius.circular(22),
          topRight: const Radius.circular(22),
        ),
        Paint()..color = lipColor!,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BrandHeaderPainter oldDelegate) =>
      oldDelegate.lipColor != lipColor;
}

/// Splash palette, sampled from the brand splash mockup: a deep petrol navy
/// (darker and greener than the app-bar navy) that warms toward teal at the
/// bottom where the waves rise. [splashBackground] is also the Android launch
/// colour, so the native-to-Flutter hand-off has no colour jump.
abstract final class SplashColors {
  static const top = Color(0xFF022D4A);
  static const background = Color(0xFF012D4A);
  static const bottom = Color(0xFF024A5E);
  static const glow = Color(0xFF0E5C70);
  static const waveBackTop = Color(0xFF02596A);
  static const waveBackBottom = Color(0xFF027A81);
  static const waveFrontStart = Color(0xFF049A96);
  static const waveFrontEnd = Color(0xFF05878D);
  static const spinner = Color(0xFF2DD4BF);
  static const spinnerHead = Color(0xFFE6FFFA);
}

/// Branded splash, built to the brand mockup: petrol-navy field with a soft
/// glow behind the mark, large wordmark and tagline, a thin teal ring loader
/// and two layered teal waves along the bottom.
///
/// Its one motion picks up exactly where the Android launch screen leaves
/// off: the mark starts centred at the system splash's size, then eases up
/// into the lockup while the wordmark, tagline, waves and loader arrive.
/// With reduced motion it shows the final composition immediately.
class SplashView extends StatefulWidget {
  const SplashView({super.key, required this.tagline});

  final String tagline;

  /// Share of the mark's SVG box the artwork spans (x 17-111 of 128).
  static const markArtRatio = 94 / 128;

  /// Mark artwork width on the Android 12+ system splash, as a share of the
  /// screen width (measured: 306 px of 1080).
  static const nativeArtWidth = 0.283;

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else if (_intro.isDismissed) {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: SplashColors.waveFrontEnd,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final h = box.maxHeight;
          // Sizes follow the mockup as shares of the screen width, capped so
          // tablets keep a phone-sized lockup.
          final w = box.maxWidth.clamp(280.0, 520.0);
          final markArt = w * 0.31;
          final markBox = markArt / SplashView.markArtRatio;
          final wordSize = w * 0.186;
          final taglineSize = (w * 0.067).clamp(16.0, 30.0);
          final spinnerSize = (w * 0.14).clamp(40.0, 64.0);
          // Lockup rhythm from the mockup: mark → wordmark → tagline centres.
          final markToWord = w * 0.29;
          final wordToTagline = w * 0.2;
          final markY = h * 0.45 - (markToWord + wordToTagline) / 2;
          final wordY = markY + markToWord;
          final taglineY = wordY + wordToTagline;

          final startScale =
              (box.maxWidth * SplashView.nativeArtWidth) / markArt;
          final startShift = h / 2 - markY;

          return AnimatedBuilder(
            animation: _intro,
            builder: (context, _) {
              final t = Curves.easeOutExpo.transform(_intro.value);
              final textT = Curves.easeOutCubic.transform(
                const Interval(0.3, 1).transform(_intro.value),
              );
              final ambientT = const Interval(0.15, 1).transform(_intro.value);
              final markScale = startScale + (1 - startScale) * t;
              final markShift = startShift * (1 - t);
              final rise = 14 * (1 - textT);

              Widget centredAt(double y, Widget child) => Positioned(
                left: 0,
                right: 0,
                top: y,
                child: FractionalTranslation(
                  translation: const Offset(0, -0.5),
                  child: Center(child: child),
                ),
              );

              // Transparent Material gives the text the theme's Inter style
              // (no Scaffold above the boot splash).
              return Material(
                type: MaterialType.transparency,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        SplashColors.top,
                        SplashColors.background,
                        SplashColors.bottom,
                      ],
                      stops: [0, 0.55, 1],
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: ambientT,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(0, (markY / h) * 2 - 1),
                              radius: 0.7,
                              colors: const [
                                Color(0x660E5C70),
                                Color(0x000E5C70),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(0, h * 0.06 * (1 - t)),
                        child: Opacity(
                          opacity: ambientT,
                          child: const CustomPaint(
                            painter: _SplashWavesPainter(),
                          ),
                        ),
                      ),
                      Semantics(
                        label: 'Tindify. ${widget.tagline}',
                        container: true,
                        child: ExcludeSemantics(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              centredAt(
                                markY + markShift,
                                Transform.scale(
                                  scale: markScale,
                                  child: _LiftedMark(
                                    size: markBox,
                                    shadow: t,
                                    morph: Curves.easeOut.transform(
                                      const Interval(
                                        0.1,
                                        0.55,
                                      ).transform(_intro.value),
                                    ),
                                  ),
                                ),
                              ),
                              centredAt(
                                wordY + rise,
                                Opacity(
                                  opacity: textT,
                                  child: Text(
                                    'Tindify',
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: wordSize,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      height: 1.1,
                                      letterSpacing: -wordSize * 0.02,
                                      shadows: const [
                                        Shadow(
                                          color: Color(0x40000F1C),
                                          offset: Offset(0, 3),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              centredAt(
                                taglineY + rise,
                                Opacity(
                                  opacity: textT,
                                  child: Text(
                                    widget.tagline,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: taglineSize,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white.withValues(
                                        alpha: 0.92,
                                      ),
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      centredAt(
                        h * 0.825,
                        Opacity(
                          opacity: const Interval(
                            0.5,
                            1,
                          ).transform(_intro.value),
                          child: _SplashSpinner(size: spinnerSize),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// The splash mark lifted off the field with a soft, offset shadow. It
/// cross-fades in from the flat inverse mark the Android system splash shows,
/// so the hand-off from the native launch screen has no jump.
class _LiftedMark extends StatelessWidget {
  const _LiftedMark({required this.size, this.shadow = 1, this.morph = 1});
  final double size;

  /// 0-1 strength; the system splash mark has no shadow, so it grows in.
  final double shadow;

  /// 0 shows the system-splash mark, 1 the full splash mark.
  final double morph;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform.translate(
          offset: Offset(0, size * 0.06 * shadow),
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: size * 0.07,
              sigmaY: size * 0.07,
            ),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                const Color(0xFF000A14).withValues(alpha: 0.4 * shadow),
                BlendMode.srcIn,
              ),
              child: SvgPicture.asset(
                _markSplashAsset,
                width: size,
                height: size,
              ),
            ),
          ),
        ),
        // Overlapping fades: the incoming mark is fully up before the
        // outgoing one leaves, so the white never dips to grey mid-way.
        if (morph < 1)
          Opacity(
            opacity: (2 - morph * 2).clamp(0.0, 1.0),
            child: TindifyMark(size: size, inverse: true),
          ),
        if (morph > 0)
          Opacity(
            opacity: (morph * 2).clamp(0.0, 1.0),
            child: SvgPicture.asset(
              _markSplashAsset,
              width: size,
              height: size,
              semanticsLabel: 'Tindify',
            ),
          ),
      ],
    );
  }
}

/// Thin ring loader with a fading teal tail, as in the mockup. Holds still
/// as a static arc when the platform asks for reduced motion.
class _SplashSpinner extends StatefulWidget {
  const _SplashSpinner({required this.size});
  final double size;

  @override
  State<_SplashSpinner> createState() => _SplashSpinnerState();
}

class _SplashSpinnerState extends State<_SplashSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: RotationTransition(
        turns: _spin,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: const _RingPainter(),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.075;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    // Faint full track, then a 300° arc fading from teal to a mint-white
    // head, as in the mockup.
    canvas.drawCircle(
      rect.center,
      arcRect.width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = SplashColors.spinner.withValues(alpha: 0.18),
    );
    canvas.drawArc(
      arcRect,
      0,
      math.pi * 2 * 0.83,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          endAngle: math.pi * 2 * 0.83,
          colors: [
            SplashColors.spinner.withValues(alpha: 0.15),
            SplashColors.spinner,
            SplashColors.spinnerHead,
          ],
          stops: const [0, 0.6, 1],
        ).createShader(arcRect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Two layered waves along the bottom, traced from the mockup: a deeper
/// teal swell that mounds at the left and climbs high on the right, behind a
/// brighter wave that crests at the left and settles low across the middle.
class _SplashWavesPainter extends CustomPainter {
  const _SplashWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final back = Path()
      ..moveTo(0, h * 0.855)
      ..cubicTo(w * 0.10, h * 0.838, w * 0.20, h * 0.855, w * 0.30, h * 0.905)
      ..cubicTo(w * 0.42, h * 0.965, w * 0.58, h * 0.975, w * 0.72, h * 0.89)
      ..cubicTo(w * 0.82, h * 0.83, w * 0.92, h * 0.815, w, h * 0.82)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      back,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [SplashColors.waveBackTop, SplashColors.waveBackBottom],
        ).createShader(Rect.fromLTWH(0, h * 0.81, w, h * 0.17)),
    );
    final front = Path()
      ..moveTo(0, h * 0.898)
      ..cubicTo(w * 0.08, h * 0.882, w * 0.18, h * 0.878, w * 0.30, h * 0.902)
      ..cubicTo(w * 0.42, h * 0.93, w * 0.50, h * 0.965, w * 0.66, h * 0.968)
      ..cubicTo(w * 0.80, h * 0.97, w * 0.92, h * 0.962, w, h * 0.955)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = const LinearGradient(
          colors: [SplashColors.waveFrontStart, SplashColors.waveFrontEnd],
        ).createShader(Rect.fromLTWH(0, h * 0.87, w, h * 0.13)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

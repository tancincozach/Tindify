import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/theme/tindify_tokens.dart';
import '../../../core/widgets/app_components.dart';

/// First-launch introduction: three pages, then store setup. Completion is
/// persisted by [onCompleted] so it is shown once.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onCompleted});

  final Future<void> Function() onCompleted;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const _pageCount = 3;
  final _controller = PageController();
  int _page = 0;
  bool _finishing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    await widget.onCompleted();
  }

  void _next() {
    if (_page == _pageCount - 1) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final pages = [
      (
        const _IntroArt(_IntroArt.store, sign: true),
        l.introTitle1,
        l.introBody1,
      ),
      (const _IntroArt(_IntroArt.sales), l.introTitle2, l.introBody2),
      (const _IntroArt(_IntroArt.utang), l.introTitle3, l.introBody3),
    ];
    final isLast = _page == _pageCount - 1;
    return Scaffold(
      backgroundColor: TindifyColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pageCount,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final (art, title, body) = pages[i];
                  return LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.xl,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: (constraints.maxHeight * 0.42).clamp(
                                  160.0,
                                  300.0,
                                ),
                                maxWidth: 420,
                              ),
                              child: art,
                            ),
                            const SizedBox(height: Spacing.xl),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 300),
                              child: Semantics(
                                header: true,
                                child: _BalancedText(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w700,
                                        height: 1.2,
                                        letterSpacing: -0.4,
                                        color: TindifyColors.navy,
                                      ),
                                ),
                              ),
                            ),
                            const SizedBox(height: Spacing.sm),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: _BalancedText(
                                body,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge
                                    ?.copyWith(
                                      fontSize: 16,
                                      height: 1.45,
                                      letterSpacing: 0,
                                      color: TindifyColors.textSecondary,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Semantics(
              label: l.introPage(_page + 1, _pageCount),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _pageCount; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: i == _page
                              ? TindifyColors.tealDark
                              : TindifyColors.border,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xl,
                Spacing.xl,
                Spacing.xl,
                Spacing.lg,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  // Skip and Next sit at the edges, as in the mockup; Next
                  // grows to fit "Get Started" on the last page.
                  final minWidth = (box.maxWidth * 0.36).clamp(112.0, 180.0);
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SizedBox(
                        width: minWidth,
                        height: 56,
                        child: OutlinedButton(
                          onPressed: _finishing ? null : _finish,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: TindifyColors.surface,
                            foregroundColor: TindifyColors.navy,
                            side: const BorderSide(color: TindifyColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.input),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(l.skip),
                        ),
                      ),
                      const SizedBox(width: Spacing.md),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: minWidth),
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.centerRight,
                            child: PrimaryButton(
                              expand: false,
                              onPressed: _finishing ? null : _next,
                              label: isLast ? l.getStarted : l.next,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One intro illustration: a flat vector scene drawn to the onboarding
/// mockup. The store scene's sign text is set in the app font over the
/// artwork, since the SVG renderer cannot load fonts for `<text>`.
class _IntroArt extends StatelessWidget {
  const _IntroArt(this.asset, {this.sign = false});

  static const store = 'assets/branding/onboarding/intro-store.svg';
  static const sales = 'assets/branding/onboarding/intro-sales.svg';
  static const utang = 'assets/branding/onboarding/intro-utang.svg';

  final String asset;
  final bool sign;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 320 / 210,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              SvgPicture.asset(asset, fit: BoxFit.contain),
              if (sign)
                // Sign board: x 118-214, y 34-64 of the 320 x 210 artwork.
                Positioned(
                  left: box.maxWidth * 118 / 320,
                  width: box.maxWidth * 96 / 320,
                  top: box.maxHeight * 34 / 210,
                  height: box.maxHeight * 30 / 210,
                  child: Center(
                    child: Text(
                      'Tindify',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: box.maxWidth * 0.058,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centred text whose lines are evened out, like CSS `text-wrap: balance`:
/// it takes the narrowest width that keeps the same number of lines, so a
/// two-line title splits near the middle instead of leaving one word behind.
class _BalancedText extends StatelessWidget {
  const _BalancedText(this.text, {this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
        );
        int linesAt(double w) {
          painter.layout(maxWidth: w);
          return painter.computeLineMetrics().length;
        }

        final lines = linesAt(box.maxWidth);
        var lo = box.maxWidth / 2;
        var hi = box.maxWidth;
        if (lines > 1) {
          for (var i = 0; i < 12; i++) {
            final mid = (lo + hi) / 2;
            if (linesAt(mid) > lines) {
              lo = mid;
            } else {
              hi = mid;
            }
          }
        }
        painter.dispose();
        return SizedBox(
          width: lines > 1 ? hi.ceilToDouble() + 1 : null,
          child: Text(text, style: style, textAlign: textAlign),
        );
      },
    );
  }
}

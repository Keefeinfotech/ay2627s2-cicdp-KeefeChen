import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';

class AuthShell extends StatelessWidget {
  const AuthShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.footer,
    this.showBack,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? footer;
  final bool? showBack;

  // Trust Blue architectural palette inspired by the reference layout
  static const Color _trustBg = Color(0xFF071324);
  static const Color _trustSurface = Color(0xFF0C1D35);
  static const Color _trustBluePrimary = Color(0xFF2563EB);
  static const Color _trustBlueBright = Color(0xFF38BDF8);
  static const Color _trustGridLine = Color(0x2638BDF8);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool canPop = showBack ?? (ModalRoute.of(context)?.canPop ?? false);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color canvas = isDark ? _trustBg : AppColors.cocoCream;

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 880;

    if (isWide) {
      return Scaffold(
        backgroundColor: _trustBg,
        body: Stack(
          children: <Widget>[
            // 1. Subtle architectural grid lines & soft Trust Blue glow
            Positioned.fill(child: CustomPaint(painter: _TrustGridPainter())),

            // 2. Main Split Content: Form Card on Left + Architectural Trust Blue Feature Frame on Right
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xxl,
                      64, // Extra top clearance below the top-left brand header
                      AppSpacing.xxl,
                      AppSpacing.xl,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        // Left: Sleek Dark-Blue Form Card
                        Expanded(
                          flex: 5,
                          child: SingleChildScrollView(
                            padding: EdgeInsets.only(
                              bottom: MediaQuery.viewInsetsOf(context).bottom,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: AppSizes.maxFormWidth,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _trustSurface.withValues(
                                      alpha: 0.92,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: _trustBlueBright.withValues(
                                        alpha: 0.22,
                                      ),
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.45,
                                        ),
                                        blurRadius: 32,
                                        offset: const Offset(0, 16),
                                      ),
                                    ],
                                  ),
                                  padding: const EdgeInsets.all(AppSpacing.xxl),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        'ACCOUNT / AUTHENTICATION',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: _trustBlueBright,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 1.2,
                                            ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        title,
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                              color: AppColors.white,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        subtitle,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: AppColors.white.withValues(
                                                alpha: 0.68,
                                              ),
                                            ),
                                      ),
                                      const SizedBox(height: AppSpacing.xl),
                                      child,
                                      if (footer != null) ...[
                                        const SizedBox(height: AppSpacing.xl),
                                        Center(child: footer),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(width: 40),

                        // Right: Rounded Architectural Trust Blue Showcase Panel
                        Expanded(
                          flex: 6,
                          child: Container(
                            height: 540,
                            decoration: BoxDecoration(
                              border: Border.all(color: _trustGridLine),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            padding: const EdgeInsets.fromLTRB(32, 32, 0, 0),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(64),
                                ),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    _trustBluePrimary.withValues(alpha: 0.42),
                                    const Color(0xFF0E2A52)
                                        .withValues(alpha: 0.65),
                                    _trustBg.withValues(alpha: 0.9),
                                  ],
                                ),
                                border: Border(
                                  top: BorderSide(
                                    color: _trustBlueBright.withValues(
                                      alpha: 0.25,
                                    ),
                                  ),
                                  left: BorderSide(
                                    color: _trustBlueBright.withValues(
                                      alpha: 0.25,
                                    ),
                                  ),
                                ),
                              ),
                              padding: const EdgeInsets.all(44),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Text(
                                    'OFFLINE-FIRST WORKSPACE',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: _trustBlueBright,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Pick up\nfrom here.',
                                    style: theme.textTheme.displaySmall
                                        ?.copyWith(
                                          color: AppColors.white,
                                          fontWeight: FontWeight.w600,
                                          height: 1.12,
                                          letterSpacing: -0.8,
                                        ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    AppConstants.tagline,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      color: AppColors.white.withValues(
                                        alpha: 0.72,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 32),
                                  const Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: <Widget>[
                                      _TrustTag(label: 'Local SQLite Storage'),
                                      _TrustTag(label: 'Smart Reminders'),
                                      _TrustTag(label: 'Auto Cloud Sync'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 3. Top-left Brand Header placed LAST so it always stays crisp on top
            Positioned(
              top: 22,
              left: 36,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _trustBluePrimary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Center(
                      child: Text(
                        'A',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    AppConstants.appName,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Mobile / Narrow Screen Layout
    final Color cardColor = isDark ? _trustSurface : AppColors.white;
    final Color cardBorder = isDark
        ? _trustBlueBright.withValues(alpha: 0.22)
        : AppColors.borderGrey;

    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: isDark ? _trustSurface : AppColors.saffron,
        foregroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: canPop
            ? IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge?.copyWith(
            color: AppColors.white,
            fontWeight: FontWeight.w600,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xxl + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.maxFormWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  const ClipOval(child: BrandMark(size: 72)),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Card(
                    elevation: 0,
                    color: cardColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      side: BorderSide(color: cardBorder),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: child,
                    ),
                  ),
                  if (footer != null) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Center(child: footer),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws the subtle architectural hairline borders and Trust Blue ambient glow.
class _TrustGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.14)
      ..strokeWidth = 1.0;

    final rightGuideX = size.width * 0.84;
    canvas.drawLine(
      Offset(rightGuideX, 0),
      Offset(rightGuideX, size.height),
      linePaint,
    );

    final bottomGuideY = size.height * 0.88;
    canvas.drawLine(
      Offset(size.width * 0.44, bottomGuideY),
      Offset(size.width, bottomGuideY),
      linePaint,
    );

    final glowRect = Rect.fromCircle(
      center: Offset(size.width * 0.72, size.height * 0.45),
      radius: size.width * 0.32,
    );
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          const Color(0xFF2563EB).withValues(alpha: 0.22),
          const Color(0xFF071324).withValues(alpha: 0.0),
        ],
      ).createShader(glowRect);

    canvas.drawCircle(
      Offset(size.width * 0.72, size.height * 0.45),
      size.width * 0.32,
      glowPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TrustTag extends StatelessWidget {
  const _TrustTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF38BDF8).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFFBAE6FD),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

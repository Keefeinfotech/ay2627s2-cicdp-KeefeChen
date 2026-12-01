import 'package:flutter/material.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../data/onboarding_store.dart';

/// A dynamic, interactive onboarding tutorial styled in Auxilia's Trust-Blue
/// mobile layout, keeping all interactive tappable demos (tasks, schedule,
/// AI assistant, and group collaboration).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.store, this.onComplete});

  final OnboardingStore? store;

  /// Used by tests and by callers that want to route the completion themselves.
  /// When omitted, the screen replaces itself with the login route.
  final VoidCallback? onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  late final OnboardingStore _store = widget.store ?? OnboardingStore();
  late final PageController _controller = PageController();
  int _index = 0;
  bool _finishing = false;
  String? _finishError;

  late final AnimationController _clickController;

  static const int _pageCount = 4;

  // Auxilia Trust-Blue Architectural Palette
  static const Color _trustBg = Color(0xFF071324);
  static const Color _trustSurface = Color(0xFF0C1D35);
  static const Color _trustBluePrimary = Color(0xFF2563EB);
  static const Color _trustBlueBright = Color(0xFF38BDF8);

  @override
  void initState() {
    super.initState();
    _clickController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _clickController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() {
      _finishing = true;
      _finishError = null;
    });

    try {
      await _store.complete();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _finishing = false;
        _finishError = 'Could not save your progress. Check your device storage and try again.';
      });
      return;
    }

    if (!mounted) return;
    if (widget.onComplete != null) {
      widget.onComplete!();
      return;
    }

    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
  }

  void _next() {
    if (_index >= _pageCount - 1) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  void _previous() {
    if (_index == 0) return;
    _controller.previousPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  void _triggerClick() {
    _clickController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final bool isLast = _index == _pageCount - 1;
    final List<_OnboardingPageData> pages = <_OnboardingPageData>[
      _OnboardingPageData(
        eyebrow: 'ORGANISE YOUR WORK',
        title: 'Organize Your Day',
        body: 'Tap a task to mark it complete — your next step stays clear.',
        preview: _TaskDemo(onTap: _triggerClick),
      ),
      _OnboardingPageData(
        eyebrow: 'STAY AHEAD OF DEADLINES',
        title: 'Keep Dates in View',
        body: 'Tap a day to inspect its schedule and track your progress.',
        preview: _ScheduleDemo(onTap: _triggerClick),
      ),
      _OnboardingPageData(
        eyebrow: 'PERSONAL ASSISTANT',
        title: 'Plan With Clarity',
        body: 'Tap the assistant to turn deadlines into clear next steps.',
        preview: _AssistantDemo(onTap: _triggerClick),
      ),
      const _OnboardingPageData(
        eyebrow: 'COLLABORATE TOGETHER',
        title: 'Stay in Sync',
        body: 'Create groups, share tasks and track progress together so nothing falls through.',
        preview: _CollaborationPreview(),
      ),
    ];

    return Scaffold(
      backgroundColor: _trustBg,
      body: Stack(
        children: <Widget>[
          // Subtle Trust-Blue architectural backdrop glow & hairlines
          Positioned.fill(
            child: CustomPaint(painter: _MobileTrustGridPainter()),
          ),

          SafeArea(
            child: Center(
              // Mobile-first phone width constraint
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  children: <Widget>[
                    // 1. Minimalist Top Row: Circular Back button (pages 2-4) + Skip
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.md,
                        AppSpacing.xs,
                      ),
                      child: SizedBox(
                        height: 44,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            if (_index > 0)
                              InkWell(
                                onTap: _finishing ? null : _previous,
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _trustSurface,
                                    border: Border.all(
                                      color: _trustBlueBright.withValues(
                                        alpha: 0.25,
                                      ),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.chevron_left_rounded,
                                    color: Colors.white70,
                                    size: 22,
                                  ),
                                ),
                              )
                            else
                              const SizedBox(width: 38),
                            TextButton(
                              onPressed: _finishing ? null : _finish,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white60,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              child: const Text(
                                'Skip',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 2. Centered Interactive Preview + Dots + Centered Title/Subtitle
                    Expanded(
                      child: PageView.builder(
                        controller: _controller,
                        itemCount: pages.length,
                        onPageChanged: (index) =>
                            setState(() => _index = index),
                        itemBuilder: (context, index) {
                          return _OnboardingPage(
                            data: pages[index],
                            pageCount: _pageCount,
                            currentIndex: _index,
                          );
                        },
                      ),
                    ),

                    // 3. Bottom Full-Width Pill Primary CTA ("Next" / "Get Started")
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        AppSpacing.xs,
                        AppSpacing.xl,
                        AppSpacing.lg,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (_finishError != null) ...<Widget>[
                            Semantics(
                              liveRegion: true,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Text(
                                  _finishError!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFFF87171),
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _finishing ? null : _next,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _trustBluePrimary,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: _trustBluePrimary
                                    .withValues(alpha: 0.5),
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: _finishing
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      isLast ? 'Get Started' : 'Next',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.preview,
  });

  final String eyebrow;
  final String title;
  final String body;
  final Widget preview;
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.data,
    required this.pageCount,
    required this.currentIndex,
  });

  final _OnboardingPageData data;
  final int pageCount;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            // Top Focal Interactive Preview Card
            data.preview,
            const SizedBox(height: 24),

            // 4-Dot Page Indicator right under the focal preview (matches reference)
            Semantics(
              label: 'Tutorial step ${currentIndex + 1} of $pageCount',
              liveRegion: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (var index = 0; index < pageCount; index++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      width: index == currentIndex ? 22 : 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 3.5),
                      decoration: BoxDecoration(
                        color: index == currentIndex
                            ? const Color(0xFF38BDF8)
                            : Colors.white24,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // Eyebrow pill
            Text(
              data.eyebrow,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF38BDF8),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 8),

            // Centered Headline (matches reference phone layout)
            Text(
              data.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 10),

            // Centered Supporting Body Copy
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                data.body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 14,
                  height: 1.48,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Subtle Trust-Blue architectural hairlines & ambient glow for mobile.
class _MobileTrustGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.08)
      ..strokeWidth = 1.0;

    canvas.drawLine(
      Offset(size.width * 0.1, 0),
      Offset(size.width * 0.1, size.height),
      linePaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.9, 0),
      Offset(size.width * 0.9, size.height),
      linePaint,
    );

    final glowCenter = Offset(size.width * 0.5, size.height * 0.34);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          const Color(0xFF2563EB).withValues(alpha: 0.22),
          const Color(0xFF071324).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: glowCenter, radius: 220));

    canvas.drawCircle(glowCenter, 220, glowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A tappable element that shows a click animation (scale down then back up).
class _Clickable extends StatefulWidget {
  const _Clickable({
    required this.child,
    required this.onTap,
    this.accentColor = AppColors.saffron,
  });

  final Widget child;
  final VoidCallback onTap;
  final Color accentColor;

  @override
  State<_Clickable> createState() => _ClickableState();
}

class _ClickableState extends State<_Clickable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scaleController;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _scale = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  void _handleTap() {
    _scaleController.forward().then((_) => _scaleController.reverse());
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

/// Trust-Blue & Weather accent colours for the interactive demos.
class _DemoWeather {
  static const Color pacific = Color(0xFF38BDF8); // bright trust sky blue
  static const Color moss = Color(0xFF34D399); // emerald teal
  static const Color malachite = AppColors.malachite;
  static const Color persimmon = AppColors.persimmon;
  static const Color saffron = AppColors.saffron;
}

/// ---------------------------------------------------------------------------
/// Page 1: Task management demo
/// ---------------------------------------------------------------------------

class _TaskDemo extends StatefulWidget {
  const _TaskDemo({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_TaskDemo> createState() => _TaskDemoState();
}

class _TaskDemoState extends State<_TaskDemo> {
  int _tappedTask = -1;

  void _onTaskTapped(int index) {
    setState(() => _tappedTask = index);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return _PreviewShell(
      label: 'This week',
      meta: '3 tasks',
      child: Column(
        children: <Widget>[
          _DemoTaskRow(
            title: 'Finish research summary',
            meta: 'Due today',
            accent: _DemoWeather.persimmon,
            checked: _tappedTask == 0,
            onTap: () => _onTaskTapped(0),
          ),
          const SizedBox(height: 10),
          _DemoTaskRow(
            title: 'Read chapter 4',
            meta: 'Tomorrow',
            accent: _DemoWeather.pacific,
            checked: _tappedTask == 1,
            onTap: () => _onTaskTapped(1),
          ),
          const SizedBox(height: 10),
          _DemoTaskRow(
            title: 'Submit lab report',
            meta: 'Completed',
            accent: _DemoWeather.malachite,
            checked: true,
            onTap: () => _onTaskTapped(2),
          ),
        ],
      ),
    );
  }
}

class _DemoTaskRow extends StatelessWidget {
  const _DemoTaskRow({
    required this.title,
    required this.meta,
    required this.accent,
    required this.checked,
    required this.onTap,
  });

  final String title;
  final String meta;
  final Color accent;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Clickable(
      accentColor: accent,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: checked
              ? accent.withValues(alpha: 0.14)
              : const Color(0xFF071324).withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: checked
                ? accent
                : const Color(0xFF38BDF8).withValues(alpha: 0.16),
            width: 1.2,
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: checked ? accent : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.xs),
                border: Border.all(color: checked ? accent : Colors.white38),
              ),
              child: checked
                  ? const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: Colors.white,
                    )
                  : null,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: checked ? Colors.white54 : Colors.white,
                      fontSize: 13,
                      decoration: checked ? TextDecoration.lineThrough : null,
                      decorationColor: Colors.white54,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// Page 2: Schedule demo
/// ---------------------------------------------------------------------------

class _ScheduleDemo extends StatefulWidget {
  const _ScheduleDemo({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_ScheduleDemo> createState() => _ScheduleDemoState();
}

class _ScheduleDemoState extends State<_ScheduleDemo> {
  int _selectedDay = 2;

  final List<String> _days = <String>['M', 'T', 'W', 'T', 'F'];
  final List<int> _dates = <int>[12, 13, 14, 15, 16];

  void _onDayTapped(int index) {
    setState(() => _selectedDay = index);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return _PreviewShell(
      label: 'Today',
      meta: 'Week 8',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              for (var index = 0; index < _days.length; index++) ...[
                Expanded(
                  child: _DemoDayChip(
                    day: _days[index],
                    date: _dates[index],
                    isSelected: _selectedDay == index,
                    color: index == _selectedDay
                        ? _DemoWeather.pacific
                        : Colors.white60,
                    onTap: () => _onDayTapped(index),
                  ),
                ),
                if (index < _days.length - 1)
                  const SizedBox(width: AppSpacing.xs),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ..._scheduleRows(),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Task progress',
                  style: TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
              ),
              Text(
                '${_selectedDay + 1} of 5 complete',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: (_selectedDay + 1) / 5,
              minHeight: 5,
              backgroundColor: Colors.white12,
              color: _DemoWeather.pacific,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _scheduleRows() {
    final rows = <Map<String, dynamic>>[
      <String, dynamic>{
        'time': '09:00',
        'title': 'Data structures',
        'color': _DemoWeather.pacific,
      },
      <String, dynamic>{
        'time': '13:00',
        'title': 'Assignment work',
        'color': _DemoWeather.moss,
      },
      <String, dynamic>{
        'time': '16:30',
        'title': 'Revision block',
        'color': _DemoWeather.persimmon,
      },
    ];

    return <Widget>[
      for (var i = 0; i < rows.length; i++) ...[
        _DemoScheduleRow(
          time: rows[i]['time'] as String,
          title: rows[i]['title'] as String,
          color: rows[i]['color'] as Color,
          onTap: () => widget.onTap(),
        ),
        if (i < rows.length - 1) const SizedBox(height: AppSpacing.xs),
      ],
    ];
  }
}

class _DemoDayChip extends StatelessWidget {
  const _DemoDayChip({
    required this.day,
    required this.date,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  final String day;
  final int date;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Clickable(
      accentColor: color,
      onTap: onTap,
      child: Column(
        children: <Widget>[
          Text(
            day,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white54,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xFF2563EB) : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: isSelected ? const Color(0xFF38BDF8) : Colors.white24,
              ),
            ),
            child: Text(
              date.toString(),
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.white70,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DemoScheduleRow extends StatelessWidget {
  const _DemoScheduleRow({
    required this.time,
    required this.title,
    required this.color,
    required this.onTap,
  });

  final String time;
  final String title;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Clickable(
      accentColor: color,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 40,
              child: Text(
                time,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Container(
              width: 3,
              height: 22,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// Page 3: AI assistant demo
/// ---------------------------------------------------------------------------

class _AssistantDemo extends StatefulWidget {
  const _AssistantDemo({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_AssistantDemo> createState() => _AssistantDemoState();
}

class _AssistantDemoState extends State<_AssistantDemo> {
  bool _assistantResponded = false;

  void _onAssistantTapped() {
    setState(() => _assistantResponded = !_assistantResponded);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return _PreviewShell(
      label: 'Assistant',
      meta: 'Study help',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!_assistantResponded) ...[
            Align(
              alignment: Alignment.centerRight,
              child: _Clickable(
                accentColor: _DemoWeather.pacific,
                onTap: _onAssistantTapped,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 220),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Text(
                    'Help me plan my week.',
                    style: TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
              ),
            ),
          ] else ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 230),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.3),
                  ),
                ),
                child: const Text(
                  "Here's your plan: Data structures at 9, Assignment work at 1, Revision at 4:30.",
                  style: TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB),
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: const Text(
                  'A',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF071324).withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.18),
                    ),
                  ),
                  child: Text(
                    _assistantResponded
                        ? 'Tap below to reset or try another prompt.'
                        : 'Start with the two deadlines this week, then block two study sessions.',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _Clickable(
            accentColor: _DemoWeather.pacific,
            onTap: _onAssistantTapped,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              decoration: BoxDecoration(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _assistantResponded ? 'Try again' : 'Ask the assistant',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF7DD3FC),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_upward_rounded,
                    size: 16,
                    color: Color(0xFF7DD3FC),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared Trust-Blue glass card shell for all 4 interactive previews.
class _PreviewShell extends StatelessWidget {
  const _PreviewShell({
    required this.label,
    required this.meta,
    required this.child,
  });

  final String label;
  final String meta;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                const Color(0xFF2563EB).withValues(alpha: 0.20),
                const Color(0xFF0C1D35).withValues(alpha: 0.94),
              ],
            ),
            border: Border.all(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.24),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    meta,
                    style: const TextStyle(
                      color: Color(0xFF7DD3FC),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// Page 4: Collaboration preview
/// ---------------------------------------------------------------------------

class _CollaborationPreview extends StatefulWidget {
  const _CollaborationPreview();

  @override
  State<_CollaborationPreview> createState() => _CollaborationPreviewState();
}

class _CollaborationPreviewState extends State<_CollaborationPreview> {
  final Set<int> _completed = <int>{};

  @override
  Widget build(BuildContext context) {
    final rows = <Map<String, dynamic>>[
      <String, dynamic>{
        'title': 'Submit assignment draft',
        'meta': 'Assigned to Maya',
        'accent': _DemoWeather.pacific,
      },
      <String, dynamic>{
        'title': 'Review project plan',
        'meta': 'Due Friday',
        'accent': _DemoWeather.moss,
      },
      <String, dynamic>{
        'title': 'Prepare presentation',
        'meta': 'In progress',
        'accent': _DemoWeather.saffron,
      },
    ];
    final double progress = _completed.length / rows.length;

    return _PreviewShell(
      label: 'Shared group',
      meta: '2 members · 5 tasks',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < rows.length; i++) ...[
            _DemoTaskRow(
              title: rows[i]['title'] as String,
              meta: rows[i]['meta'] as String,
              accent: rows[i]['accent'] as Color,
              checked: _completed.contains(i),
              onTap: () => setState(() {
                if (!_completed.add(i)) {
                  _completed.remove(i);
                }
              }),
            ),
            if (i < rows.length - 1) const SizedBox(height: 10),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Group progress',
                  style: TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
              ),
              Text(
                '${_completed.length} of ${rows.length} complete',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: Colors.white12,
              color: _DemoWeather.pacific,
            ),
          ),
        ],
      ),
    );
  }
}

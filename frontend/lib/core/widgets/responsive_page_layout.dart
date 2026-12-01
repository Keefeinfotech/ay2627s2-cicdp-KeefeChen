import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// A layout wrapper that provides consistent responsive behavior across pages.
/// Handles max-width constraints, padding, and empty state routing.
class ResponsivePageLayout extends StatelessWidget {
  const ResponsivePageLayout({
    super.key,
    required this.child,
    this.showAppBar = true,
    this.appBar,
    this.bottomNavigationBar,
    this.backgroundColor,
  });

  final Widget child;
  final bool showAppBar;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isMobile = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      backgroundColor: backgroundColor ?? scheme.surface,
      appBar: showAppBar ? (appBar ?? _buildAppBar(context)) : null,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.maxContentWidth),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              isMobile ? AppSpacing.md : AppSpacing.lg,
              isMobile ? AppSpacing.md : AppSpacing.xl,
              isMobile ? AppSpacing.md : AppSpacing.lg,
              isMobile ? AppSpacing.md : AppSpacing.lg,
            ),
            child: child,
          ),
        ),
      ),
      bottomNavigationBar: bottomNavigationBar,
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AppBar(
      backgroundColor: theme.colorScheme.surface,
      foregroundColor: theme.colorScheme.onSurface,
      elevation: 0,
      title: const Text('Auxilia'),
    );
  }
}

/// Responsive grid that adapts column count based on available width.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 240,
    this.spacing = 16,
    this.runSpacing = 16,
  });

  final List<Widget> children;
  final double minItemWidth;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        // Fallback to screen width if parent passes unbounded constraints (e.g. inside a Row)
        final double rawWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;

        // Guard against 0 or negative width during mobile viewport resize transitions
        if (!rawWidth.isFinite || rawWidth <= 0) {
          return const SizedBox.shrink();
        }

        final int columns = (rawWidth / minItemWidth).floor().clamp(1, 6);
        final double totalSpacing = spacing * (columns - 1);
        final double itemWidth = ((rawWidth - totalSpacing) / columns).clamp(
          0.0,
          rawWidth,
        );

        return Wrap(
          spacing: spacing,
          runSpacing: runSpacing,
          children: <Widget>[
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}

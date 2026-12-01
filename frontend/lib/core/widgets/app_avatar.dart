import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/avatar_style.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// User avatar with a chosen photo, initials (or a legacy glyph), and a
/// consistent 48px touch target.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    this.name,
    this.email,
    this.size = 36,
    this.onDark = false,
    this.onTap,
    this.tooltip = 'Account',
    this.style,
  });

  final String? name;
  final String? email;
  final double size;
  final bool onDark;
  final VoidCallback? onTap;
  final String tooltip;

  /// User-chosen accent and glyph. Null keeps the default Trust Blue initials.
  final AvatarStyle? style;

  String get _initials {
    final String source = (name?.trim().isNotEmpty ?? false)
        ? name!.trim()
        : (email?.trim() ?? '');
    if (source.isEmpty) return '';

    final parts = source
        .split(RegExp(r'[\s@._-]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return source.characters.first.toUpperCase();
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return '${parts.first.characters.first}${parts.last.characters.first}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final AvatarStyle? style = this.style;
    final Color background = onDark
        ? Colors.white.withValues(alpha: 0.16)
        : (style?.accent.background ?? scheme.primary);
    final Color foreground = onDark ? Colors.white : scheme.onPrimary;
    final String initials = _initials;
    final String? glyph = style?.usesGlyph == true ? style!.glyph : null;

    // A corrupted preference should never break the shell; fall back to the
    // initials instead.
    Uint8List? imageBytes;
    if (style?.usesImage == true) {
      try {
        imageBytes = base64Decode(style!.imageData!);
      } on FormatException {
        imageBytes = null;
      }
    }

    final Widget avatar = CircleAvatar(
      radius: size / 2,
      backgroundColor: background,
      backgroundImage: imageBytes != null ? MemoryImage(imageBytes) : null,
      child: imageBytes != null
          ? null
          : glyph != null
          ? Text(glyph, style: TextStyle(fontSize: size * 0.42, height: 1))
          : initials.isEmpty
          ? Icon(
              Icons.person_outline_rounded,
              size: size * 0.5,
              color: foreground,
            )
          : Text(
              initials,
              style: TextStyle(
                color: foreground,
                fontSize: size * 0.34,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
    );

    final Widget wrapped = SizedBox(
      width: AppSizes.touchTarget,
      height: AppSizes.touchTarget,
      child: Center(
        child: Container(
          decoration: onDark
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                )
              : null,
          child: avatar,
        ),
      ),
    );

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: onTap != null,
        label: tooltip,
        child: onTap == null
            ? wrapped
            : InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: wrapped,
              ),
      ),
    );
  }
}

/// A small brand-consistent tile used for logos and feature icons.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 48, this.onDark = false});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color foreground = onDark ? AppColors.deepNavy : Colors.white;

    return Semantics(
      label: 'Auxilia',
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: onDark
                ? const [Color(0xFFFFFFFF), Color(0xFFE2E8F0)]
                : const [Color(0xFF1D4ED8), Color(0xFF2563EB)],
          ),
          borderRadius: BorderRadius.circular(size * 0.28),
          boxShadow: [
            BoxShadow(
              color: (onDark ? Colors.white : AppColors.trustBlue).withValues(
                alpha: 0.30,
              ),
              blurRadius: size * 0.4,
              offset: Offset(0, size * 0.12),
            ),
          ],
        ),
        child: Text(
          'A',
          style: theme.textTheme.titleLarge?.copyWith(
            color: foreground,
            fontSize: size * 0.48,
            fontWeight: FontWeight.w700,
            height: 1,
            letterSpacing: -0.5,
          ),
        ),
      ),
    );
  }
}

/// Brand mark plus the Auxilia wordmark.
class BrandLockup extends StatelessWidget {
  const BrandLockup({
    super.key,
    this.onDark = false,
    this.markSize = 52,
    this.showTagline = false,
    this.alignment = CrossAxisAlignment.start,
  });

  final bool onDark;
  final double markSize;
  final bool showTagline;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color titleColor = onDark
        ? Colors.white
        : theme.colorScheme.onSurface;
    final Color muted = onDark
        ? Colors.white.withValues(alpha: 0.72)
        : theme.colorScheme.onSurfaceVariant;

    // The lockup is a logo treatment rather than body copy, so cap its text
    // scaling. This keeps the wordmark intact on narrow screens without
    // truncating it when the user enlarges system text.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          BrandMark(size: markSize, onDark: onDark),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: alignment,
              children: <Widget>[
                Text(
                  'Auxilia',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                if (showTagline) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    AppConstants.tagline,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

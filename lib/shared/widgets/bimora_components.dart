import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme.dart';
import '../../data/models/guidance_session.dart';

class BimoraLogo extends StatelessWidget {
  const BimoraLogo({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final symbolSize = compact ? 28.0 : 34.0;
    final fontSize = compact ? 22.0 : 26.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/logo/bimora-symbol.svg',
          width: symbolSize,
          height: symbolSize,
          semanticsLabel: 'Logo Bimora',
        ),
        const SizedBox(width: 8),
        RichText(
          text: TextSpan(
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: BimoraColors.midnightIndigo,
            ),
            children: const [
              TextSpan(text: 'bimora'),
              TextSpan(
                text: '.',
                style: TextStyle(color: BimoraColors.purple),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class BimoraCard extends StatelessWidget {
  const BimoraCard({
    super.key,
    required this.child,
    this.color = BimoraColors.white,
    this.padding = const EdgeInsets.all(16),
    this.shadowOffset = 4,
    this.onTap,
    this.semanticsLabel,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final double shadowOffset;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(10);
    // Reserve right/bottom margin so the hard offset shadow never clips inside scroll views.
    final container = Container(
      margin: EdgeInsets.only(right: shadowOffset, bottom: shadowOffset),
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius,
        border: Border.all(color: BimoraColors.ink, width: 2),
        boxShadow: [
          BoxShadow(
            color: BimoraColors.ink,
            offset: Offset(shadowOffset, shadowOffset),
            blurRadius: 0,
            spreadRadius: 0,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: borderRadius,
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );

    if (semanticsLabel == null) return container;
    return Semantics(
      label: semanticsLabel,
      button: onTap != null,
      child: container,
    );
  }
}

class BimoraButton extends StatefulWidget {
  const BimoraButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = BimoraColors.purpleAction,
    this.foregroundColor = BimoraColors.white,
    this.expand = false,
    this.compact = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  final Color foregroundColor;
  final bool expand;
  final bool compact;
  final bool loading;

  @override
  State<BimoraButton> createState() => _BimoraButtonState();
}

class _BimoraButtonState extends State<BimoraButton> {
  bool _pressed = false;
  bool _focused = false;
  bool _hovered = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  Widget build(BuildContext context) {
    final shadow = widget.compact ? 2.0 : 3.0;
    final activeOffset = _pressed && _enabled ? shadow - 1 : 0.0;
    final currentShadow = _pressed && _enabled ? 1.0 : shadow;
    final radius = BorderRadius.circular(8);

    final bgColor = !_enabled
        ? BimoraColors.lavenderMist
        : (_hovered && widget.color == BimoraColors.purpleAction
            ? BimoraColors.midnightIndigo
            : widget.color);
    final fgColor = !_enabled ? BimoraColors.textSecondary : widget.foregroundColor;

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      child: Focus(
        onFocusChange: (value) => setState(() => _focused = value),
        child: MouseRegion(
          cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 75),
            margin: EdgeInsets.only(right: shadow, bottom: shadow),
            transform: Matrix4.translationValues(activeOffset, activeOffset, 0),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: radius,
              border: Border.all(
                color: _focused ? BimoraColors.purpleAction : BimoraColors.ink,
                width: _focused ? 3 : 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: BimoraColors.ink,
                  offset: Offset(currentShadow, currentShadow),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _enabled ? widget.onPressed : null,
                onHighlightChanged: (v) {
                  if (_enabled) setState(() => _pressed = v);
                },
                borderRadius: radius,
                child: Container(
                  width: widget.expand ? double.infinity : null,
                  constraints: BoxConstraints(minHeight: widget.compact ? 40 : 48),
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 12 : 18,
                    vertical: widget.compact ? 8 : 12,
                  ),
                  child: Row(
                    mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.loading) ...[
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: fgColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ] else if (widget.icon != null) ...[
                        Icon(widget.icon, size: 18, color: fgColor),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          widget.label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fgColor,
                            fontSize: widget.compact ? 13 : 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BimoraTagBadge extends StatelessWidget {
  const BimoraTagBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(color: BimoraColors.ink, width: 1.8),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: BimoraColors.ink),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              letterSpacing: 0.25,
              fontWeight: FontWeight.w800,
              color: BimoraColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class BimoraStatusBadge extends StatelessWidget {
  const BimoraStatusBadge({super.key, required this.status});

  final SessionStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      SessionStatus.draf => ('DRAF', BimoraColors.lavenderMist),
      SessionStatus.ditranskripsi => ('DITRANSKRIPSI', BimoraColors.lavender),
      SessionStatus.dikoreksi => ('DIKOREKSI', BimoraColors.lemon),
      SessionStatus.selesai => ('SELESAI', BimoraColors.mint),
    };
    return BimoraTagBadge(label: label, backgroundColor: color);
  }
}

class BimoraProgressCard extends StatelessWidget {
  const BimoraProgressCard({
    super.key,
    required this.title,
    required this.progress,
    this.subtitle,
  });

  final String title;
  final double progress;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final value = progress.clamp(0.0, 1.0);
    return BimoraCard(
      color: BimoraColors.lavender,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: Theme.of(context).textTheme.titleMedium),
              ),
              Text(
                '${(value * 100).round()}%',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: Theme.of(context).textTheme.bodyMedium),
          ],
          const SizedBox(height: 12),
          Container(
            height: 16,
            decoration: BoxDecoration(
              color: BimoraColors.white,
              border: Border.all(color: BimoraColors.ink, width: 2),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: value,
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: BimoraColors.purpleAction,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BimoraEmptyState extends StatelessWidget {
  const BimoraEmptyState({
    super.key,
    required this.title,
    required this.description,
    this.icon = Icons.auto_stories_outlined,
    this.color = BimoraColors.lemon,
    this.action,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return BimoraCard(
      color: color,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: BimoraColors.ink),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (action != null) ...[
            const SizedBox(height: 16),
            action!,
          ],
        ],
      ),
    );
  }
}

class BimoraFilterChip extends StatelessWidget {
  const BimoraFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? BimoraColors.midnightIndigo : BimoraColors.white,
        shape: StadiumBorder(
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelected,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: selected ? BimoraColors.white : BimoraColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

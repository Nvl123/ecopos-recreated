import 'package:flutter/material.dart';

import '../theme.dart';

// -----------------------------------------------------------------------------
// Page scaffolding
// -----------------------------------------------------------------------------

/// Page layout used by every pushed screen: coloured status bar, header area
/// (green by default), scrollable/body area and optional bottom action bar.
class EcoScaffold extends StatelessWidget {
  const EcoScaffold({
    super.key,
    required this.header,
    required this.body,
    this.bottom,
    this.headerColor = EcoColors.header,
    this.statusColor = EcoColors.headerDeep,
    this.bodyColor = EcoColors.bg,
    this.bottomColor = EcoColors.bg,
  });

  final Widget header;
  final Widget body;
  final Widget? bottom;
  final Color headerColor;
  final Color statusColor;
  final Color bodyColor;
  final Color bottomColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: statusColor,
      body: SafeArea(
        bottom: bottom == null,
        child: Column(
          children: [
            ColoredBox(
              color: headerColor,
              child: SizedBox(width: double.infinity, child: header),
            ),
            Expanded(
              child: ColoredBox(
                color: bodyColor,
                child: SizedBox(width: double.infinity, child: body),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: bottom == null
          ? null
          : ColoredBox(
              color: bottomColor,
              child: SafeArea(top: false, child: bottom!),
            ),
    );
  }
}

/// Header row (55dp) with an optional leading action, title, subtitle and
/// trailing actions.
class EcoAppBar extends StatelessWidget {
  const EcoAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.titleSpacing = 18,
    this.color = EcoColors.greenDeep,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final double titleSpacing;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 55,
      child: Row(
        children: [
          if (leading != null) ...[
            const SizedBox(width: 8),
            leading!,
            SizedBox(width: titleSpacing),
          ] else
            const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ecoText(
                    size: 20,
                    weight: FontWeight.w700,
                    color: color,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ecoText(
                        size: 12.5,
                        color: color.withValues(alpha: 0.92),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ...actions,
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

/// Square icon button used in app bars and fields.
class EcoIconButton extends StatelessWidget {
  const EcoIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 26,
    this.color = EcoColors.greenDeep,
    this.tooltip,
    this.boxSize = 44,
    this.iconWidget,
  });

  final IconData? icon;
  final Widget? iconWidget;
  final VoidCallback? onTap;
  final double size;
  final Color color;
  final String? tooltip;
  final double boxSize;

  @override
  Widget build(BuildContext context) {
    final child = SizedBox(
      width: boxSize,
      height: boxSize,
      child: Center(
        child: iconWidget ??
            Icon(icon, size: size, color: color),
      ),
    );
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(boxSize / 2),
          child: child,
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Search field
// -----------------------------------------------------------------------------

class EcoSearchField extends StatelessWidget {
  const EcoSearchField({
    super.key,
    this.hint = 'Nama / SKU / Barcode',
    this.controller,
    this.onChanged,
    this.onSubmitted,
  });

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      alignment: Alignment.center,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        style: ecoText(size: 16, color: EcoColors.textDark),
        cursorColor: EcoColors.greenDeep,
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: ecoText(size: 16.5, color: const Color(0xFFADADAD)),
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 18, right: 14),
            child: Icon(Icons.search_rounded, size: 26, color: Color(0xFF858585)),
          ),
          contentPadding: const EdgeInsets.only(right: 18),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Buttons & switches
// -----------------------------------------------------------------------------

/// Pill shaped button used for primary actions (Bayar Lunas, Lanjut, Selesai).
class EcoPillButton extends StatelessWidget {
  const EcoPillButton({
    super.key,
    required this.label,
    this.onTap,
    this.height = 46,
    this.backgroundColor = EcoColors.header,
    this.foregroundColor = const Color(0xFF2F622B),
    this.disabledBackgroundColor = const Color(0xFFDDDDDD),
    this.disabledForegroundColor = const Color(0xFF8F8F8F),
    this.borderColor,
    this.fontSize = 17,
    this.fontWeight = FontWeight.w700,
    this.leading,
  });

  final String label;
  final VoidCallback? onTap;
  final double height;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color disabledBackgroundColor;
  final Color disabledForegroundColor;
  final Color? borderColor;
  final double fontSize;
  final FontWeight fontWeight;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg = enabled ? backgroundColor : disabledBackgroundColor;
    final fg = enabled ? foregroundColor : disabledForegroundColor;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: bg,
        shape: StadiumBorder(
          side: borderColor != null && enabled
              ? BorderSide(color: borderColor!, width: 1.2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (leading != null)
                  Positioned(left: 20, child: leading!),
                Text(
                  label,
                  style: ecoText(
                    size: fontSize,
                    weight: fontWeight,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom switch matching the reference (blue knob when on, gray when off).
class EcoSwitch extends StatelessWidget {
  const EcoSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            width: 40,
            height: 24,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? const Color(0xFFC7D5EE) : const Color(0xFFA8A8A8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: value ? EcoColors.blue : const Color(0xFFFAFAFA),
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined square action tile with a caption underneath.
class EcoActionTile extends StatelessWidget {
  const EcoActionTile({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.size = 58,
    this.iconSize = 27,
    this.labelSize = 12.5,
    this.labelWeight = FontWeight.w400,
    this.iconColor = const Color(0xFF757575),
    this.labelColor = const Color(0xFF757575),
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final double labelSize;
  final FontWeight labelWeight;
  final Color iconColor;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFD8D8D8), width: 1),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: iconSize, color: iconColor),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: ecoText(
            size: labelSize,
            weight: labelWeight,
            color: labelColor,
          ),
        ),
      ],
    );
  }
}

/// Row distributing four (or more) action tiles evenly across the width.
class EcoActionRow extends StatelessWidget {
  const EcoActionRow({super.key, required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final child in children) Expanded(child: Center(child: child)),
      ],
    );
    return padding == null ? row : Padding(padding: padding!, child: row);
  }
}

// -----------------------------------------------------------------------------
// Chips & tabs
// -----------------------------------------------------------------------------

Color categoryColor(String category) {
  switch (category) {
    case 'Minuman':
      return EcoColors.chipBlue;
    case 'mie':
      return EcoColors.teal;
    case 'Rokok':
      return const Color(0xFFE28B3C);
    default:
      return EcoColors.chipGray;
  }
}

/// Small category label shown under product names.
class EcoCategoryChip extends StatelessWidget {
  const EcoCategoryChip({super.key, required this.category, this.color});

  final String category;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 17,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color ?? categoryColor(category),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        category,
        style: ecoText(
          size: 11.5,
          weight: FontWeight.w400,
          color: Colors.white,
          height: 1.05,
        ),
      ),
    );
  }
}

/// Filter chip used on Tambah Transaksi.
class EcoFilterChip extends StatelessWidget {
  const EcoFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? EcoColors.blue : EcoColors.blueChip,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: ecoText(
              size: 15,
              weight: FontWeight.w700,
              color: EcoColors.blueDark,
            ),
          ),
        ),
      ),
    );
  }
}

class EcoTabItem {
  const EcoTabItem({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// Horizontally scrollable pill tab bar placed in green headers.
class EcoTabBar extends StatefulWidget {
  const EcoTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.height = 55,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
  });

  final List<EcoTabItem> items;
  final int selected;
  final ValueChanged<int> onChanged;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  State<EcoTabBar> createState() => _EcoTabBarState();
}

class _EcoTabBarState extends State<EcoTabBar> {
  final ScrollController _controller = ScrollController();

  @override
  void didUpdateWidget(covariant EcoTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
    }
  }

  void _revealSelected() {
    if (!mounted || !_controller.hasClients) return;
    final max = _controller.position.maxScrollExtent;
    double target;
    if (widget.selected == 0) {
      target = 0;
    } else if (widget.selected == widget.items.length - 1) {
      target = max;
    } else {
      target = _controller.offset;
    }
    if ((target - _controller.offset).abs() > 0.5) {
      _controller.animateTo(
        target.clamp(0.0, max),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: widget.padding,
        itemCount: widget.items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final item = widget.items[index];
          final selected = index == widget.selected;
          return Center(
            child: Semantics(
              selected: selected,
              button: true,
              child: Material(
                color: selected ? const Color(0xFFF2FCF2) : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => widget.onChanged(index),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.icon,
                          size: 19,
                          color: selected
                              ? EcoColors.greenDeep
                              : const Color(0xFF347A2D),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          item.label,
                          style: ecoText(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: selected
                                ? EcoColors.greenDeep
                                : const Color(0xFF347A2D),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Floating action button
// -----------------------------------------------------------------------------

class EcoFab extends StatelessWidget {
  const EcoFab({super.key, required this.onTap, this.icon = Icons.add_rounded});

  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Tambah',
      child: Material(
        color: EcoColors.blue,
        shape: const CircleBorder(),
        elevation: 4,
        shadowColor: const Color(0x66000000),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Icon(icon, size: 30, color: EcoColors.blueDark),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Reusable form controls
// -----------------------------------------------------------------------------

/// White pill-shaped outlined input container matching the reference forms.
class EcoOutlinedField extends StatelessWidget {
  const EcoOutlinedField({
    super.key,
    required this.child,
    this.onTap,
    this.height = 50,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final Widget child;
  final VoidCallback? onTap;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      height: height,
      padding: padding,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(color: const Color(0xFFC6C6C6), width: 1.1),
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(height / 2),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

/// Circular checkbox used in forms and export options.
class EcoRoundCheckbox extends StatelessWidget {
  const EcoRoundCheckbox({super.key, required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: value ? EcoColors.blue : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: value ? EcoColors.blue : const Color(0xFF9FB3DD),
          width: 1.6,
        ),
      ),
      alignment: Alignment.center,
      child: value
          ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
          : null,
    );
  }
}

/// Full-width row with a bold label on the left and an [EcoSwitch] on the right.
class EcoLabeledSwitchRow extends StatelessWidget {
  const EcoLabeledSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: ecoText(
                  size: 15,
                  weight: FontWeight.w700,
                  color: const Color(0xFF555555),
                ),
              ),
            ),
            EcoSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Misc helpers
// -----------------------------------------------------------------------------

class DashedDivider extends StatelessWidget {
  const DashedDivider({
    super.key,
    this.color = const Color(0xFFB7B7B7),
    this.height = 1.2,
    this.dashWidth = 4,
    this.dashGap = 4,
  });

  final Color color;
  final double height;
  final double dashWidth;
  final double dashGap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _DashedLinePainter(
          color: color,
          strokeWidth: height,
          dashWidth: dashWidth,
          dashGap: dashGap,
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  _DashedLinePainter({
    required this.color,
    required this.strokeWidth,
    required this.dashWidth,
    required this.dashGap,
  });

  final Color color;
  final double strokeWidth;
  final double dashWidth;
  final double dashGap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth;
    final y = size.height / 2;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + dashWidth).clamp(0, size.width), y),
        paint,
      );
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.dashWidth != dashWidth ||
      oldDelegate.dashGap != dashGap;
}

void showEcoSnack(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1900),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
}

Future<void> showEcoInfoDialog(
  BuildContext context, {
  required String title,
  required String message,
  String actionLabel = 'Mengerti',
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(
            actionLabel,
            style: ecoText(
              size: 14.5,
              weight: FontWeight.w700,
              color: EcoColors.greenDeep,
            ),
          ),
        ),
      ],
    ),
  );
}

Future<bool> showEcoConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String cancelLabel = 'Batal',
  String confirmLabel = 'Ya',
  Color confirmColor = EcoColors.greenDeep,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(
            cancelLabel,
            style: ecoText(
              size: 14.5,
              weight: FontWeight.w700,
              color: EcoColors.text,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            confirmLabel,
            style: ecoText(
              size: 14.5,
              weight: FontWeight.w700,
              color: confirmColor,
            ),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Standard bottom sheet shell with a drag handle and rounded top corners.
class EcoSheetShell extends StatelessWidget {
  const EcoSheetShell({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD5D5D5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 6),
            Flexible(
              child: Padding(
                padding: padding ?? EdgeInsets.zero,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Empty state used by placeholder tabs / lists.
class EcoEmptyPlaceholder extends StatelessWidget {
  const EcoEmptyPlaceholder({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: EcoColors.blueLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: EcoColors.blueGray),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: ecoText(
                size: 16,
                weight: FontWeight.w700,
                color: EcoColors.text,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: ecoText(size: 13.5, color: EcoColors.textSoft, height: 1.35),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 8),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

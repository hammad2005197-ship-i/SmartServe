import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/theme.dart';

enum ButtonVariant { primary, outlined, danger, success, text }

/// GLOBAL LOADING BUTTON — used for every button that starts an async operation.
///  * shows a circular spinner inside the same button immediately
///  * disables itself (no double submits) while the Future runs
///  * keeps its original size
///  * shows a success or meaningful error message, then re-enables (try/catch/finally)
class LoadingButton extends StatefulWidget {
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final ButtonVariant variant;
  final String? successMessage;
  final String loadingText;
  final double height;
  final bool expand;
  final Color? color;

  const LoadingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = ButtonVariant.primary,
    this.successMessage,
    this.loadingText = 'Please wait...',
    this.height = 52,
    this.expand = true,
    this.color,
  });

  @override
  State<LoadingButton> createState() => _LoadingButtonState();
}

class _LoadingButtonState extends State<LoadingButton> {
  bool _loading = false;

  Future<void> _run() async {
    if (_loading || widget.onPressed == null) return;
    setState(() => _loading = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await widget.onPressed!();
      if (widget.successMessage != null) {
        messenger?.showSnackBar(SnackBar(content: Text(widget.successMessage!), backgroundColor: AppColors.success));
      }
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(errorText(e)), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color get _bg {
    if (widget.color != null) return widget.color!;
    switch (widget.variant) {
      case ButtonVariant.danger:
        return AppColors.danger;
      case ButtonVariant.success:
        return AppColors.success;
      default:
        return AppColors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filled = widget.variant != ButtonVariant.outlined && widget.variant != ButtonVariant.text;
    final fg = filled ? Colors.white : _bg;
    final child = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: _loading
          ? Row(
              key: const ValueKey('loading'),
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg)),
                const SizedBox(width: 12),
                Flexible(child: Text(widget.loadingText, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg))),
              ],
            )
          : Row(
              key: const ValueKey('idle'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[Icon(widget.icon, size: 20, color: fg), const SizedBox(width: 8)],
                Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );
    final onTap = (_loading || widget.onPressed == null) ? null : _run;
    final size = Size(widget.expand ? double.infinity : 0, widget.height);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

    Widget btn;
    if (widget.variant == ButtonVariant.outlined) {
      btn = OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: size,
          foregroundColor: _bg,
          side: BorderSide(color: _bg, width: 1.4),
          shape: shape,
        ),
        child: child,
      );
    } else if (widget.variant == ButtonVariant.text) {
      btn = TextButton(onPressed: onTap, style: TextButton.styleFrom(minimumSize: size, foregroundColor: _bg), child: child);
    } else {
      btn = ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          minimumSize: size,
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _bg.withValues(alpha: _loading ? 0.85 : 0.4),
          disabledForegroundColor: Colors.white,
          shape: shape,
          elevation: 0,
        ),
        child: child,
      );
    }
    return SizedBox(height: widget.height, width: widget.expand ? double.infinity : null, child: btn);
  }
}

/// Turns any error into a readable message.
String errorText(Object e) {
  if (e is ApiException) return e.message;
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring(11) : 'Something went wrong. Please try again.';
}

void showSuccess(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.success));

void showError(BuildContext context, Object e) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e)), backgroundColor: AppColors.danger));

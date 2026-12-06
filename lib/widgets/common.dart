import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../utils/formatters.dart';
import 'loading_button.dart';

/* ============================ text field ============================ */
class AppTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final int maxLines;
  final String? hint;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final TextInputAction? action;
  final Widget? suffix;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;

  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.icon,
    this.obscure = false,
    this.keyboardType,
    this.validator,
    this.maxLines = 1,
    this.hint,
    this.enabled = true,
    this.onChanged,
    this.action,
    this.suffix,
    this.maxLength,
    this.inputFormatters,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hidden = widget.obscure;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: widget.controller,
        obscureText: _hidden,
        keyboardType: widget.keyboardType,
        validator: widget.validator,
        maxLines: widget.obscure ? 1 : widget.maxLines,
        enabled: widget.enabled,
        onChanged: widget.onChanged,
        textInputAction: widget.action,
        maxLength: widget.maxLength,
        inputFormatters: widget.inputFormatters,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          prefixIcon: widget.icon == null ? null : Icon(widget.icon),
          alignLabelWithHint: widget.maxLines > 1,
          suffixIcon: widget.obscure
              ? IconButton(
                  icon: Icon(_hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : widget.suffix,
        ),
      ),
    );
  }
}

/* ============================ cards & layout ============================ */
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.navy))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const StatTile({super.key, required this.label, required this.value, required this.icon, this.color = AppColors.blue});
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy)),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          ),
        ]),
      );
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});
  static Color colorFor(String s) {
    switch (s) {
      case 'Completed':
      case 'Approved':
      case 'Resolved':
      case 'Active':
        return AppColors.success;
      case 'Pending':
      case 'Submitted':
      case 'UnderReview':
        return AppColors.warning;
      case 'Accepted':
      case 'InProgress':
        return AppColors.blue;
      default:
        return AppColors.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = colorFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(humanize(status), style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/* ============================ loading / empty / error ============================ */
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

/// Skeleton placeholders shown while lists load.
class SkeletonList extends StatefulWidget {
  final int count;
  final double height;
  const SkeletonList({super.key, this.count = 5, this.height = 84});
  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        itemCount: widget.count,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => Container(
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(const Color(0xFFEFF3F8), const Color(0xFFE2E8F0), _c.value),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  const EmptyView({super.key, required this.icon, required this.title, this.message, this.action});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(color: AppColors.lightBlue, shape: BoxShape.circle),
              child: Icon(icon, size: 40, color: AppColors.blue),
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted)),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

class ErrorView extends StatelessWidget {
  final Object error;
  final Future<void> Function() onRetry;
  const ErrorView({super.key, required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => EmptyView(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load',
        message: errorText(error),
        action: SizedBox(width: 160, child: LoadingButton(label: 'Retry', icon: Icons.refresh, onPressed: onRetry, height: 44)),
      );
}

/// Generic async loader with loading / error / data states and pull-to-refresh support.
class AsyncLoader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final Widget? loading;
  const AsyncLoader({super.key, required this.load, required this.builder, this.loading});
  @override
  State<AsyncLoader<T>> createState() => AsyncLoaderState<T>();
}

class AsyncLoaderState<T> extends State<AsyncLoader<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) return widget.loading ?? const SkeletonList();
    if (_error != null && _data == null) return ErrorView(error: _error!, onRetry: reload);
    return widget.builder(context, _data as T, reload);
  }
}

/* ============================ images ============================ */
/// Loads a private file from the backend with the session token.
class AuthImage extends StatelessWidget {
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool admin;
  const AuthImage(this.path, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.admin = false});

  @override
  Widget build(BuildContext context) {
    final api = ApiClient.instance;
    return Image.network(
      api.fileUrl(path),
      headers: api.fileHeaders(admin: admin),
      width: width,
      height: height,
      fit: fit,
      loadingBuilder: (c, child, p) => p == null
          ? child
          : SizedBox(width: width, height: height, child: const Center(child: CircularProgressIndicator(strokeWidth: 2))),
      errorBuilder: (_, __, ___) => Container(
        width: width,
        height: height,
        color: AppColors.lightBlue,
        child: const Icon(Icons.broken_image_outlined, color: AppColors.textMuted),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  final String? path;
  final String name;
  final double size;
  final bool admin;
  const Avatar({super.key, this.path, required this.name, this.size = 48, this.admin = false});
  @override
  Widget build(BuildContext context) {
    final initials = name.trim().isEmpty
        ? '?'
        : name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: path == null
            ? Container(
                color: AppColors.lightBlue,
                alignment: Alignment.center,
                child: Text(initials, style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
              )
            : AuthImage(path!, width: size, height: size, admin: admin),
      ),
    );
  }
}

void openImage(BuildContext context, String path, {bool admin = false}) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(child: InteractiveViewer(child: AuthImage(path, fit: BoxFit.contain, admin: admin))),
    ),
  ));
}

/* ============================ category icons ============================ */
IconData categoryIcon(String name) {
  const map = <String, IconData>{
    'electrical_services': Icons.electrical_services,
    'plumbing': Icons.plumbing,
    'format_paint': Icons.format_paint,
    'carpenter': Icons.carpenter,
    'foundation': Icons.foundation,
    'grid_on': Icons.grid_on,
    'roofing': Icons.roofing,
    'home_work': Icons.home_work,
    'construction': Icons.construction,
    'kitchen': Icons.kitchen,
    'bathtub': Icons.bathtub,
    'chair': Icons.chair,
    'ac_unit': Icons.ac_unit,
    'handyman': Icons.handyman,
    'water_drop': Icons.water_drop,
    'cleaning_services': Icons.cleaning_services,
    'build': Icons.build,
    'window': Icons.window,
    'hardware': Icons.hardware,
    'layers': Icons.layers,
    'solar_power': Icons.solar_power,
    'pest_control': Icons.pest_control,
    'yard': Icons.yard,
    'security': Icons.security,
  };
  return map[name] ?? Icons.home_repair_service;
}

const categoryIconNames = [
  'build', 'electrical_services', 'plumbing', 'format_paint', 'carpenter', 'foundation', 'grid_on', 'roofing',
  'home_work', 'construction', 'kitchen', 'bathtub', 'chair', 'ac_unit', 'handyman', 'water_drop',
  'cleaning_services', 'window', 'hardware', 'layers', 'solar_power', 'pest_control', 'yard', 'security',
];

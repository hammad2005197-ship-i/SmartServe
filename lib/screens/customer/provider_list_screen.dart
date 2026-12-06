import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../repositories/repositories.dart';
import '../../services/location_service.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/provider_card.dart';

/// Search + filter providers by category, location, experience, rating and availability.
class ProviderListScreen extends StatefulWidget {
  final ServiceCategory? category;
  final String initialSort;
  final bool autofocusSearch;
  const ProviderListScreen({super.key, this.category, this.initialSort = 'recommended', this.autofocusSearch = false});
  @override
  State<ProviderListScreen> createState() => _ProviderListScreenState();
}

class _ProviderListScreenState extends State<ProviderListScreen> {
  final _search = TextEditingController();
  final _location = TextEditingController();
  Timer? _debounce;
  List<ServiceCategory> _categories = [];
  int? _categoryId;
  String? _experience;
  double? _minRating;
  bool _availableOnly = false;
  late String _sort = widget.initialSort;
  double? _lat;
  double? _lng;

  List<ProviderCard>? _results;
  Object? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.category?.id;
    CatalogRepository.categories().then((r) {
      if (mounted) setState(() => _categories = r.categories);
    }).catchError((_) {});
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await CatalogRepository.searchProviders(
        categoryId: _categoryId,
        q: _search.text.trim(),
        location: _location.text.trim(),
        experience: _experience,
        minRating: _minRating,
        availableOnly: _availableOnly,
        sort: _sort,
        lat: _lat,
        lng: _lng,
      );
      if (mounted) setState(() => _results = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  Future<void> _openFilters() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Filters', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
                DropdownButtonFormField<int?>(
                key: ValueKey('category-$_categoryId'),
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'Service category', prefixIcon: Icon(Icons.category_outlined)),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('All categories')),
                  ..._categories.map((cat) => DropdownMenuItem<int?>(value: cat.id, child: Text(cat.name))),
                ],
                onChanged: (v) => set(() => _categoryId = v),
              ),
              const SizedBox(height: 14),
              AppTextField(controller: _location, label: 'Location (city / area)', icon: Icons.location_on_outlined),
                DropdownButtonFormField<String?>(
                key: ValueKey('experience-$_experience'),
                initialValue: _experience,
                decoration: const InputDecoration(labelText: 'Experience', prefixIcon: Icon(Icons.workspace_premium_outlined)),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Any experience')),
                  ...experienceOptions.map((e) => DropdownMenuItem<String?>(value: e, child: Text(e))),
                ],
                onChanged: (v) => set(() => _experience = v),
              ),
              const SizedBox(height: 16),
              const Text('Minimum rating', style: TextStyle(fontWeight: FontWeight.w600)),
              Wrap(spacing: 8, children: [
                for (final r in [null, 3.0, 4.0, 4.5])
                  ChoiceChip(
                    label: Text(r == null ? 'Any' : '$r ★+'),
                    selected: _minRating == r,
                    onSelected: (_) => set(() => _minRating = r),
                  ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available now only'),
                value: _availableOnly,
                onChanged: (v) => set(() => _availableOnly = v),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => set(() {
                      _categoryId = null;
                      _experience = null;
                      _minRating = null;
                      _availableOnly = false;
                      _location.clear();
                    }),
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(onPressed: () => Navigator.pop(c), child: const Text('Apply')),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
    _load();
  }

  Future<void> _nearMe() async {
    final p = await LocationService.current();
    _lat = p.latitude;
    _lng = p.longitude;
    _sort = 'nearby';
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final title = _categories.where((c) => c.id == _categoryId).map((c) => c.name).firstOrNull ?? widget.category?.name ?? 'Find providers';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                autofocus: widget.autofocusSearch,
                onChanged: _onSearch,
                decoration: const InputDecoration(hintText: 'Search by name or service', prefixIcon: Icon(Icons.search)),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: AppColors.blue, minimumSize: const Size(52, 52)),
              onPressed: _openFilters,
              icon: const Icon(Icons.tune),
            ),
          ]),
        ),
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), children: [
            for (final s in const [['recommended', 'Recommended'], ['top', 'Top rated'], ['experience', 'Most experienced']])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s[1]),
                  selected: _sort == s[0],
                  onSelected: (_) {
                    setState(() => _sort = s[0]);
                    _load();
                  },
                ),
              ),
            SizedBox(
              width: 120,
              child: LoadingButton(label: 'Near me', icon: Icons.near_me, height: 36, variant: _sort == 'nearby' ? ButtonVariant.primary : ButtonVariant.outlined, onPressed: _nearMe),
            ),
          ]),
        ),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _body() {
    if (_loading && _results == null) return const SkeletonList(height: 140);
    if (_error != null && _results == null) return ErrorView(error: _error!, onRetry: _load);
    final list = _results ?? [];
    if (list.isEmpty) {
      return const EmptyView(icon: Icons.person_search_outlined, title: 'No providers found', message: 'Try another category, location or filter.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => ProviderTile(provider: list[i]),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../navigation/app_router.dart';
import '../screens/customer/provider_profile_screen.dart';
import '../utils/formatters.dart';
import 'common.dart';

/// Provider card: picture, name, category, experience, rating, reviews, location, availability, View Profile.
class ProviderTile extends StatelessWidget {
  final ProviderCard provider;
  final bool compact;
  const ProviderTile({super.key, required this.provider, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final p = provider;
    final open = () => push(context, ProviderProfileScreen(providerId: p.id));
    final availability = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.circle, size: 9, color: p.available ? AppColors.success : AppColors.textMuted),
      const SizedBox(width: 4),
      Text(p.available ? 'Available' : 'Busy', style: TextStyle(fontSize: 12, color: p.available ? AppColors.success : AppColors.textMuted)),
    ]);
    final rating = Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.star_rounded, color: Color(0xFFF5B301), size: 18),
      Text(' ${p.rating.toStringAsFixed(1)}', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(' (${p.reviews} reviews)', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
    ]);
    final location = Row(children: [
      const Icon(Icons.location_on_outlined, size: 15, color: AppColors.textMuted),
      const SizedBox(width: 2),
      Expanded(
        child: Text(
          p.distanceKm != null ? '${p.location} • ${p.distanceKm!.toStringAsFixed(1)} km' : p.location,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ),
    ]);

    if (compact) {
      return AppCard(
        onTap: open,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(path: p.picture, name: p.name, size: 46),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(p.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.blue, fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          rating,
          const SizedBox(height: 4),
          Text('Experience: ${p.experience}', style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
          location,
          const Spacer(),
          Row(children: [
            availability,
            const Spacer(),
            SizedBox(
              height: 34,
              child: FilledButton(
                onPressed: open,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12), backgroundColor: AppColors.blue),
                child: const Text('View Profile', style: TextStyle(fontSize: 12)),
              ),
            ),
          ]),
        ]),
      );
    }
    return AppCard(
      onTap: open,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Avatar(path: p.picture, name: p.name, size: 60),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              availability,
            ]),
            Text(p.category, style: const TextStyle(color: AppColors.blue, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            rating,
            const SizedBox(height: 4),
            Text('Experience: ${p.experience}${p.startingPrice != null ? '  •  From ${pkr(p.startingPrice)}' : ''}', style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 4),
            location,
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(height: 38, child: OutlinedButton(onPressed: open, style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)), child: const Text('View Profile'))),
            ),
          ]),
        ),
      ]),
    );
  }
}

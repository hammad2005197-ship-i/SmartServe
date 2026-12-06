import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../orders/book_order_screen.dart';

class ProviderProfileScreen extends StatelessWidget {
  final int providerId;
  const ProviderProfileScreen({super.key, required this.providerId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Provider profile')),
      body: AsyncLoader<Map<String, dynamic>>(
        load: () => CatalogRepository.providerProfile(providerId),
        builder: (context, d, reload) {
          final p = Map<String, dynamic>.from(d['provider']);
          final services = (d['services'] as List).cast<Map>();
          final reviews = (d['reviews'] as List).cast<Map>();
          final canBook = p['CanBook'] == true && toBool(p['IsAvailable']);
          return Column(children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: reload,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  AppCard(
                    child: Column(children: [
                      Avatar(path: p['ProfilePicture'], name: p['FullName'] ?? '', size: 92),
                      const SizedBox(height: 12),
                      Text(p['FullName'] ?? '', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                      Text(p['CategoryName'] ?? '', style: const TextStyle(color: AppColors.blue, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 14),
                      Row(children: [
                        _metric(Icons.star_rounded, toNum(p['Rating']).toStringAsFixed(1), '${p['Reviews']} reviews'),
                        _metric(Icons.workspace_premium_outlined, p['Experience'] ?? '', 'Experience'),
                        _metric(Icons.task_alt, '${p['CompletedJobs']}', 'Jobs done'),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(Icons.location_on_outlined, color: AppColors.blue),
                        const SizedBox(width: 8),
                        Expanded(child: Text(p['ServiceLocation'] ?? '')),
                        StatusChip(toBool(p['IsAvailable']) ? 'Available' : 'Busy'),
                      ]),
                      const Divider(height: 24),
                      const Text('About', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(p['Description'] ?? '', style: const TextStyle(height: 1.45)),
                      const SizedBox(height: 8),
                      Text('Member since ${fmtDate(p['MemberSince'])}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ]),
                  ),
                  const SectionTitle('Services & prices'),
                  if (services.isEmpty)
                    const AppCard(child: Text('Price will be quoted after you share your requirements.', style: TextStyle(color: AppColors.textMuted)))
                  else
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: services
                            .map((s) => ListTile(
                                  leading: const Icon(Icons.sell_outlined, color: AppColors.blue),
                                  title: Text(s['Title'] ?? ''),
                                  subtitle: Text(s['Unit'] ?? ''),
                                  trailing: Text(pkr(toNum(s['Price'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                                ))
                            .toList(),
                      ),
                    ),
                  const SectionTitle('Reviews'),
                  if (reviews.isEmpty)
                    const AppCard(child: Text('No reviews yet.', style: TextStyle(color: AppColors.textMuted)))
                  else
                    ...reviews.map((r) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Text(r['CustomerName'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                                const Spacer(),
                                ...List.generate(5, (i) => Icon(i < toInt(r['Stars']) ? Icons.star_rounded : Icons.star_border_rounded, size: 18, color: const Color(0xFFF5B301))),
                              ]),
                              if ((r['Comment'] ?? '').toString().isNotEmpty) ...[const SizedBox(height: 6), Text(r['Comment'])],
                              const SizedBox(height: 4),
                              Text(timeAgo(r['CreatedAt']), style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                            ]),
                          ),
                        )),
                ]),
              ),
            ),
            SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(color: AppColors.white, border: Border(top: BorderSide(color: AppColors.border))),
                child: ElevatedButton.icon(
                  onPressed: canBook
                      ? () => push(context, BookOrderScreen(providerId: providerId, providerName: p['FullName'] ?? '', category: p['CategoryName'] ?? ''))
                      : null,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(canBook ? 'Book this provider' : 'Not accepting orders right now'),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }

  Widget _metric(IconData icon, String value, String label) => Expanded(
        child: Column(children: [
          Icon(icon, color: AppColors.blue),
          const SizedBox(height: 4),
          Text(value, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
        ]),
      );
}

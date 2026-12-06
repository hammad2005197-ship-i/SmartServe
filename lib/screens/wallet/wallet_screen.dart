import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../payments/topup_screen.dart';

/// Provider wallet: balance, earnings, commission due, transactions, payments and top-up history.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final _key = GlobalKey<AsyncLoaderState<Map<String, dynamic>>>();

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(title: const Text('Wallet'), automaticallyImplyLeading: Navigator.canPop(context)),
        body: AsyncLoader<Map<String, dynamic>>(
          key: _key,
          load: WalletRepository.wallet,
          builder: (context, d, reload) {
            final w = Map<String, dynamic>.from(d['wallet']);
            final tx = (d['transactions'] as List).cast<Map>();
            final topups = (d['topups'] as List).cast<Map>();
            final payments = (d['payments'] as List).cast<Map>();
            final balance = toNum(w['balance']);
            return NestedScrollView(
              headerSliverBuilder: (_, __) => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [AppColors.teal, AppColors.navy]),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Available balance', style: TextStyle(color: Color(0xFFD7F0F0))),
                          const SizedBox(height: 4),
                          Text(pkr(balance), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                          if (w['freeMode'] == true)
                            const Text('Free mode: no commission is charged right now', style: TextStyle(color: Color(0xFFBFF2D7), fontSize: 12)),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: 170,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.teal, minimumSize: const Size(0, 44)),
                              onPressed: () async {
                                await push(context, const TopUpScreen());
                                reload();
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('Add funds'),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: StatTile(label: 'Total earnings', value: pkr(toNum(w['totalEarnings'])), icon: Icons.trending_up, color: AppColors.success)),
                        const SizedBox(width: 10),
                        Expanded(child: StatTile(label: 'Commission due', value: pkr(toNum(w['commissionDue'])), icon: Icons.receipt_outlined, color: AppColors.danger)),
                      ]),
                      const SizedBox(height: 10),
                      StatTile(label: 'Total commission paid • current rate ${w['commissionPercent']}%', value: pkr(toNum(w['totalCommission'])), icon: Icons.percent, color: AppColors.indigo),
                    ]),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: TabBar(labelColor: AppColors.teal, indicatorColor: AppColors.teal, tabs: [Tab(text: 'Transactions'), Tab(text: 'Top-ups'), Tab(text: 'Payments')]),
                ),
              ],
              body: TabBarView(children: [
                _list(tx, (t) => ListTile(
                      leading: CircleAvatar(
                        backgroundColor: toNum(t['Amount']) >= 0 ? const Color(0xFFE6F6EE) : const Color(0xFFFFEDED),
                        child: Icon(toNum(t['Amount']) >= 0 ? Icons.south_west : Icons.north_east, color: toNum(t['Amount']) >= 0 ? AppColors.success : AppColors.danger),
                      ),
                      title: Text(humanize(t['Type'])),
                      subtitle: Text('${t['Note'] ?? ''}\n${fmtDateTime(t['CreatedAt'])}'),
                      isThreeLine: true,
                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text('${toNum(t['Amount']) >= 0 ? '+' : ''}${pkr(toNum(t['Amount']))}',
                            style: TextStyle(fontWeight: FontWeight.w700, color: toNum(t['Amount']) >= 0 ? AppColors.success : AppColors.danger)),
                        Text('Bal ${pkr(toNum(t['BalanceAfter']))}', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                      ]),
                    )),
                _list(topups, (t) => ListTile(
                      leading: const Icon(Icons.add_card, color: AppColors.teal),
                      title: Text('${pkr(toNum(t['Amount']))} • ${t['Method']}'),
                      subtitle: Text('Txn ${t['TransactionId']} • ${fmtDateTime(t['CreatedAt'])}${t['RejectReason'] != null ? '\nReason: ${t['RejectReason']}' : ''}'),
                      trailing: StatusChip(t['Status'] ?? ''),
                    )),
                _list(payments, (p) => ListTile(
                      leading: const Icon(Icons.receipt_long, color: AppColors.blue),
                      title: Text('Order #${p['OrderId']} • ${pkr(toNum(p['OrderAmount']))}'),
                      subtitle: Text('Commission ${p['CommissionPct']}% = ${pkr(toNum(p['CommissionAmount']))}${toBool(p['FreeMode']) ? ' (free mode)' : ''}'),
                      trailing: Text(pkr(toNum(p['ProviderAmount'])), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.success)),
                    )),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _list(List<Map> items, Widget Function(Map) row) {
    if (items.isEmpty) return const EmptyView(icon: Icons.inbox_outlined, title: 'Nothing here yet');
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(indent: 16, endIndent: 16),
      itemBuilder: (_, i) => row(items[i]),
    );
  }
}

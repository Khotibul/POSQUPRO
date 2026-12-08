import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../providers/transaction_provider.dart';
import '../models/transaction.dart';
import 'transaction_detail_screen.dart';

class TransactionsScreen extends StatefulWidget {
  final bool embedded;
  const TransactionsScreen({super.key, this.embedded = false});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  static const _months = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
    'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TransactionProvider>().loadTransactions(refresh: true);
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Riwayat Transaksi', style: TextStyle(fontSize: 18)),
        leading: widget.embedded
            ? null
            : IconButton(icon: const Icon(Icons.arrow_back_rounded, size: 22), onPressed: () => Navigator.pop(context)),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            color: Colors.white,
            child: TextField(
              controller: _searchController,
              onChanged: (v) {
                setState(() {}); // tampilkan/sembunyikan tombol hapus pencarian
                _searchDebounce?.cancel();
                _searchDebounce =
                    Timer(const Duration(milliseconds: 300), () => provider.search(v));
              },
              decoration: InputDecoration(
                hintText: 'Cari no. invoice atau pelanggan...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                prefixIconConstraints: const BoxConstraints(minWidth: 42),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          provider.search('');
                          setState(() {});
                        },
                      ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                filled: true,
                fillColor: AppColors.surface,
              ),
            ),
          ),
          if (provider.transactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${provider.transactions.length}${provider.hasMore ? '+' : ''} transaksi',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                    ),
                  ),
                  const Icon(Icons.arrow_downward_rounded, size: 12, color: AppColors.textMuted),
                  const SizedBox(width: 4),
                  const Text('Terbaru', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
            ),
          Expanded(
            child: provider.isLoading && provider.transactions.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : provider.transactions.isEmpty
                    ? _buildEmpty()
                    : RefreshIndicator(
                        onRefresh: () => provider.loadTransactions(refresh: true),
                        child: _buildList(provider),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 80),
      children: const [
        Icon(Icons.receipt_long_rounded, size: 54, color: AppColors.border),
        SizedBox(height: 14),
        Text(
          'Belum ada transaksi',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
        ),
        SizedBox(height: 4),
        Text(
          'Transaksi yang selesai diproses akan muncul di sini.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _buildList(TransactionProvider provider) {
    final items = <Object>[];
    String? lastGroup;
    for (final transaction in provider.transactions) {
      final group = _dayLabel(transaction.createdAt);
      if (group != lastGroup) {
        items.add(group);
        lastGroup = group;
      }
      items.add(transaction);
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: items.length + (provider.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == items.length) {
          provider.loadTransactions();
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final item = items[index];
        if (item is String) {
          return _buildDateHeader(item);
        }
        return _buildCard(context, item as Transaction);
      },
    );
  }

  Widget _buildDateHeader(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1, color: AppColors.border)),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context, Transaction t) {
    final isSell = t.type == 'sell';
    final accent = isSell ? AppColors.success : AppColors.primary;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
        boxShadow: AppShadows.soft,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TransactionDetailScreen(transaction: t)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isSell ? AppColors.successLight : AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isSell ? Icons.south_west_rounded : Icons.north_east_rounded,
                    color: accent,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              t.invoiceNumber ?? '#${t.id}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _buildStatusChip(t.status),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        t.customerName ?? t.supplierName ?? t.userName ?? 'Pelanggan Umum',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(Icons.schedule_rounded, size: 11, color: AppColors.textMuted),
                          const SizedBox(width: 4),
                          Text(
                            _timeLabel(t.createdAt),
                            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                          ),
                          const SizedBox(width: 8),
                          Container(width: 3, height: 3, decoration: const BoxDecoration(color: AppColors.textMuted, shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Text(
                            '${t.items.length} item',
                            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatCurrency(t.total),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isSell ? 'Penjualan' : 'Pembelian',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: accent),
                    ),
                  ],
                ),
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    final normalized = status.toLowerCase();
    final isCompleted = normalized == 'completed';
    final isCancelled = normalized == 'cancelled' || normalized == 'void';
    final color = isCompleted
        ? AppColors.success
        : isCancelled
            ? AppColors.danger
            : AppColors.warning;
    final background = isCompleted
        ? AppColors.successLight
        : isCancelled
            ? AppColors.dangerLight
            : AppColors.warningLight;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(5)),
      child: Text(
        status,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  String _dayLabel(DateTime? date) {
    if (date == null) return 'Tanpa Tanggal';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Hari Ini';
    if (diff == 1) return 'Kemarin';
    return '${date.day} ${_months[date.month - 1]} ${date.year}';
  }

  String _timeLabel(DateTime? date) {
    if (date == null) return '--:--';
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
}

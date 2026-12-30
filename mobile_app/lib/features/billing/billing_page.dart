import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_state.dart';
import '../../core/auth/role.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_table.dart';

class BillingPage extends StatefulWidget {
  const BillingPage({super.key});

  @override
  State<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends State<BillingPage> {
  String _q = '';
  String? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final st = queryParam(context, 'status');
      if (st != null) setState(() { _status = st; });
    });
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = {Role.admin, Role.accountant}.contains(context.read<AuthState>().user!.role);
    final ready = queryParam(context, 'tab') == 'ready';
    return DefaultTabController(
      length: 2,
      initialIndex: ready ? 1 : 0,
      child: PageBody(children: [
        PageHeader(
          title: 'Billing',
          subtitle: 'Invoices for consultation, laboratory, pharmacy and admission charges',
          actions: [
            if (canCreate)
              FilledButton.icon(
                  onPressed: () => context.go('/app/billing/new'),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Generate bill')),
          ],
        ),
        const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
          Tab(icon: Icon(Icons.receipt_long_rounded, size: 18), text: 'Invoices'),
          Tab(icon: Icon(Icons.pending_actions_rounded, size: 18), text: 'Ready to bill'),
        ]),
        const SizedBox(height: 16),
        Builder(builder: (context) {
          final c = DefaultTabController.of(context);
          return AnimatedBuilder(
            animation: c,
            builder: (_, _) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: c.index == 0 ? _invoices() : ReadyToBill(key: const ValueKey('ready'), canCreate: canCreate),
            ),
          );
        }),
      ]),
    );
  }

  Widget _invoices() {
    final service = context.read<Services>().billing;
    return Column(key: const ValueKey('invoices'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        SearchField(hint: 'Search invoice no, patient', onChanged: (v) => setState(() { _q = v; })),
        SegmentedButton<String?>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: null, label: Text('All')),
            ButtonSegment(value: 'UNPAID', label: Text('Unpaid')),
            ButtonSegment(value: 'PARTIALLY_PAID', label: Text('Partial')),
            ButtonSegment(value: 'PAID', label: Text('Paid')),
            ButtonSegment(value: 'CANCELLED', label: Text('Cancelled')),
          ],
          selected: {_status},
          onSelectionChanged: (s) => setState(() { _status = s.first; }),
        ),
      ]),
      const SizedBox(height: 16),
      PagedTable<Invoice>(
        reloadKey: '$_q|$_status',
        loader: (p, s) => service.invoices(q: _q, status: _status, page: p, size: s),
        onRowTap: (i) => context.go('/app/billing/${i.id}'),
        emptyMessage: 'No invoices found',
        emptyIcon: Icons.receipt_long_outlined,
        columns: [
          TableCol('Invoice', (i) => Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.invoiceNo, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(Fmt.dateTime(i.createdAt), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ])),
          TableCol('Patient', (i) => InkWell(
                onTap: () => context.go('/app/patients/${i.patientId}'),
                child: Text('${i.patientName}\n${i.patientNo}',
                    style: const TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w600)),
              )),
          TableCol('Total', (i) => Text(Fmt.money(i.total), style: const TextStyle(fontWeight: FontWeight.w700)), numeric: true),
          TableCol('Paid', (i) => Text(Fmt.money(i.paidAmount)), numeric: true),
          TableCol('Balance', (i) => Text(Fmt.money(i.balance),
              style: TextStyle(color: i.balance > 0 ? AppColors.danger : AppColors.success, fontWeight: FontWeight.w700)), numeric: true),
          TableCol('Status', (i) => StatusChip(i.status)),
          TableCol('', (i) => const Icon(Icons.chevron_right_rounded)),
        ],
      ),
    ]);
  }
}

/// Patients whose completed consultations, lab tests, dispensed medicines or discharged stays are not on an
/// invoice yet. Accountants and admins create the invoice in one click; reception sees who still has to pay.
class ReadyToBill extends StatefulWidget {
  const ReadyToBill({super.key, required this.canCreate, this.limit, this.compact = false});

  final bool canCreate;
  final int? limit;
  final bool compact;

  @override
  State<ReadyToBill> createState() => _ReadyToBillState();
}

class _ReadyToBillState extends State<ReadyToBill> {
  late Future<List<Map<String, dynamic>>> _future = context.read<Services>().billing.unbilledPatients();

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        future: _future,
        onRetry: () => setState(() { _future = context.read<Services>().billing.unbilledPatients(); }),
        builder: (context, all) {
          if (all.isEmpty) {
            return const EmptyState(message: 'Everything is billed: no completed services waiting', icon: Icons.verified_rounded);
          }
          final list = widget.limit == null ? all : all.take(widget.limit!).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!widget.compact)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                    '${all.length} patient(s) · ${Fmt.money(all.fold<double>(0, (t, p) => t + asDouble(p['total'])))} not yet invoiced',
                    style: const TextStyle(color: AppColors.textSecondary)),
              ),
            for (final p in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  onTap: () => context.go('/app/patients/${p['patientId']}'),
                  leading: Avatar('${p['patientName']}', size: 40),
                  title: Text('${p['patientName']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      '${p['patientNo']} · ${p['items']} item(s) · ${Fmt.money(asDouble(p['total']))}'
                      '${p['oldest'] != null ? ' · since ${Fmt.date(asDate(p['oldest']))}' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  trailing: widget.canCreate
                      ? (widget.compact
                          ? IconButton(
                              tooltip: 'Create invoice',
                              onPressed: () => context.go('/app/billing/new?patientId=${p['patientId']}'),
                              icon: const Icon(Icons.receipt_rounded, color: AppColors.primary))
                          : FilledButton(
                              onPressed: () => context.go('/app/billing/new?patientId=${p['patientId']}'),
                              child: const Text('Create invoice')))
                      : null,
                ),
              ),
          ]);
        },
      );
}

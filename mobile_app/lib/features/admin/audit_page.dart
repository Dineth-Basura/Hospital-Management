import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import '../../services/api_services.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_table.dart';

class AuditPage extends StatefulWidget {
  const AuditPage({super.key});

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) => PageBody(children: [
        const PageHeader(title: 'Audit Log', subtitle: 'Every sign-in and data change, with user, time and source address'),
        SearchField(hint: 'Search user, action or detail', onChanged: (v) => setState(() { _q = v; })),
        const SizedBox(height: 16),
        PagedTable<Map<String, dynamic>>(
          reloadKey: _q,
          pageSize: 25,
          loader: (p, s) => context.read<Services>().admin.auditLogs(q: _q, page: p, size: s),
          emptyMessage: 'No audit entries',
          columns: [
            TableCol('Time', (a) => Text(Fmt.dateTime(asDate(a['occurredAt'])))),
            TableCol('User', (a) => Text(a['username'] as String? ?? '-', style: const TextStyle(fontWeight: FontWeight.w600))),
            TableCol('Action', (a) {
              final action = a['action'] as String;
              final bad = action.contains('FAILED') || action.contains('LOCKED') || action.contains('BLOCKED');
              return Text(action, style: TextStyle(color: bad ? AppColors.danger : AppColors.primary, fontWeight: FontWeight.w700));
            }),
            TableCol('Entity', (a) => Text('${a['entityType'] ?? ''}${a['entityId'] != null ? ' #${a['entityId']}' : ''}')),
            TableCol('Details', (a) => SizedBox(width: 320, child: Text(a['details'] as String? ?? '', overflow: TextOverflow.ellipsis))),
            TableCol('IP', (a) => Text(a['ipAddress'] as String? ?? '')),
          ],
        ),
      ]);
}

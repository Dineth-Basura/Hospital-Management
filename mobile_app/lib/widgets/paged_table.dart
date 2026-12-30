import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../models/common.dart';
import 'common.dart';
import 'page_body.dart';

class TableCol<T> {
  const TableCol(this.label, this.cell, {this.numeric = false});

  final String label;
  final Widget Function(T row) cell;
  final bool numeric;
}

/// Server-paginated table with loading, empty and error states. Change [reloadKey] to reload from page 0.
class PagedTable<T> extends StatefulWidget {
  const PagedTable({
    super.key,
    required this.loader,
    required this.columns,
    this.reloadKey,
    this.onRowTap,
    this.emptyMessage = 'No records found',
    this.emptyIcon = Icons.inbox_outlined,
    this.pageSize = 15,
  });

  final Future<PageResult<T>> Function(int page, int size) loader;
  final List<TableCol<T>> columns;
  final Object? reloadKey;
  final void Function(T row)? onRowTap;
  final String emptyMessage;
  final IconData emptyIcon;
  final int pageSize;

  @override
  State<PagedTable<T>> createState() => _PagedTableState<T>();
}

class _PagedTableState<T> extends State<PagedTable<T>> with PullToRefresh {
  int _page = 0;
  Future<PageResult<T>>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PagedTable<T> old) {
    super.didUpdateWidget(old);
    if (old.reloadKey != widget.reloadKey) {
      _page = 0;
      _load();
    }
  }

  @override
  void reload() => _load();

  void _load() => setState(() { _future = widget.loader(_page, widget.pageSize); });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder<PageResult<T>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonList(rows: 6);
          }
          if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _load);
          final data = snap.data!;
          if (data.content.isEmpty) return EmptyState(message: widget.emptyMessage, icon: widget.emptyIcon);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LayoutBuilder(
              builder: (context, c) => c.maxWidth < 600
                  ? _cards(data.content)
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minWidth: c.maxWidth),
                        child: DataTable(
                          showCheckboxColumn: false,
                          headingRowHeight: 46,
                          dataRowMinHeight: 52,
                          dataRowMaxHeight: 64,
                          horizontalMargin: 20,
                          columnSpacing: 28,
                          columns: widget.columns
                              .map((col) => DataColumn(label: Text(col.label.toUpperCase()), numeric: col.numeric))
                              .toList(),
                          rows: [
                            for (final (i, row) in data.content.indexed)
                              DataRow(
                                onSelectChanged: widget.onRowTap == null ? null : (_) => widget.onRowTap!(row),
                                cells: [
                                  for (final (ci, col) in widget.columns.indexed)
                                    DataCell(ci == 0 ? col.cell(row).entrance(index: i) : col.cell(row)),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Text(
                    'Showing ${data.page * data.size + 1}–${data.page * data.size + data.content.length} of ${data.totalElements}',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                ),
                IconButton(
                  tooltip: 'Previous page',
                  onPressed: _page > 0
                      ? () {
                          _page--;
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text('${data.page + 1} / ${data.totalPages == 0 ? 1 : data.totalPages}'),
                IconButton(
                  tooltip: 'Next page',
                  onPressed: _page + 1 < data.totalPages
                      ? () {
                          _page++;
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ]),
            ),
          ]);
        },
      ),
    ).entrance(index: 1);
  }

  /// Phone layout: each row becomes a compact card (first column as the title, actions top-right).
  Widget _cards(List<T> rows) {
    final cols = widget.columns;
    final actions = cols.where((c) => c.label.isEmpty).toList();
    final fields = cols.skip(1).where((c) => c.label.isNotEmpty).toList();
    return Column(children: [
      for (final (i, row) in rows.indexed)
        InkWell(
          onTap: widget.onRowTap == null ? null : () => widget.onRowTap!(row),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            decoration: BoxDecoration(
              border: i == 0 ? null : const Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    // The title cell is usually a non-wrapping row (avatar + name); shrink it rather than overflow.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        child: cols.first.cell(row),
                      ),
                    ),
                  ),
                ),
                for (final a in actions) a.cell(row),
              ]),
              const SizedBox(height: 6),
              for (final f in fields)
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    SizedBox(
                      width: 110,
                      child: Text(f.label,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                    Expanded(child: Align(alignment: Alignment.centerLeft, child: f.cell(row))),
                  ]),
                ),
            ]),
          ),
        ).entrance(index: i),
    ]);
  }
}

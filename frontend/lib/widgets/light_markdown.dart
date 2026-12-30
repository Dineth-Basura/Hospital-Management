import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Shows the little Markdown the assistant uses: bold, headings, lists and tables. Everything else stays plain text,
/// and links are never made clickable.
class LightMarkdown extends StatelessWidget {
  const LightMarkdown(this.text, {super.key});

  final String text;

  static final _bullet = RegExp(r'^\s*[-*•]\s+');
  static final _number = RegExp(r'^\s*(\d+)[.)]\s+');
  static final _heading = RegExp(r'^#{1,6}\s+');
  static final _tableRule = RegExp(r'^\|?[\s:|-]+\|?$');

  /// Text with **bold** parts; a single * or ` is removed.
  static TextSpan inline(String s, {TextStyle? style}) {
    final parts = s.split('**');
    // An odd number of ** means one is not a pair: show the text as it is.
    if (parts.length.isEven) return TextSpan(text: s, style: style);
    return TextSpan(style: style, children: [
      for (final (i, p) in parts.indexed)
        TextSpan(text: p.replaceAll('`', ''), style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null),
    ]);
  }

  static List<String> _cells(String line) {
    var l = line.trim();
    if (l.startsWith('|')) l = l.substring(1);
    if (l.endsWith('|')) l = l.substring(0, l.length - 1);
    return l.split('|').map((c) => c.trim()).toList();
  }

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final out = <Widget>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        out.add(const SizedBox(height: 8));
        continue;
      }
      if (line.trim().startsWith('|') && i + 1 < lines.length && lines[i + 1].contains('-') && _tableRule.hasMatch(lines[i + 1].trim())) {
        final rows = [_cells(line)];
        i++;
        while (i + 1 < lines.length && lines[i + 1].trim().startsWith('|')) {
          rows.add(_cells(lines[++i]));
        }
        out.add(_table(rows));
        continue;
      }
      final number = _number.firstMatch(line);
      if (_bullet.hasMatch(line) || number != null) {
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: number == null ? 16 : 24, child: Text(number == null ? '•' : '${number[1]}.')),
            Expanded(child: Text.rich(inline(line.replaceFirst(number == null ? _bullet : _number, '')))),
          ]),
        ));
      } else if (_heading.hasMatch(line)) {
        out.add(Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 4),
          child: Text.rich(inline(line.replaceFirst(_heading, ''), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
        ));
      } else {
        out.add(Text.rich(inline(line)));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: out);
  }

  Widget _table(List<List<String>> rows) {
    final columns = rows.first.length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: AppColors.border),
          children: [
            for (final (r, row) in rows.indexed)
              TableRow(
                decoration: r == 0 ? const BoxDecoration(color: AppColors.background) : null,
                children: [
                  for (var c = 0; c < columns; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Text.rich(inline(c < row.length ? row[c] : '',
                          style: TextStyle(fontSize: 13, fontWeight: r == 0 ? FontWeight.w700 : null))),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

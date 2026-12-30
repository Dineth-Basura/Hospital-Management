/// Builds a CSV file. Cells that a spreadsheet would run as a formula (text typed by the public can start with = + - @)
/// are made harmless with a leading apostrophe; plain numbers stay numbers.
String toCsv(List<List<String>> rows) => rows.map((r) => r.map(_cell).join(',')).join('\r\n');

String _cell(String v) {
  final risky = v.isNotEmpty && '=+-@\t\r'.contains(v[0]) && double.tryParse(v) == null;
  return '"${(risky ? "'$v" : v).replaceAll('"', '""')}"';
}

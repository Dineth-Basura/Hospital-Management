/// Shared JSON helpers and the paginated result envelope used by list endpoints.
int? asInt(dynamic v) => v == null ? null : (v is int ? v : (v as num).toInt());

double asDouble(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);

DateTime? asDate(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();

String? asStr(dynamic v) => v?.toString();

class PageResult<T> {
  PageResult({required this.content, required this.page, required this.size, required this.totalElements, required this.totalPages});

  final List<T> content;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;

  factory PageResult.fromJson(Map<String, dynamic> j, T Function(Map<String, dynamic>) f) => PageResult(
        content: (j['content'] as List).map((e) => f(e as Map<String, dynamic>)).toList(),
        page: j['page'] as int,
        size: j['size'] as int,
        totalElements: asInt(j['totalElements'])!,
        totalPages: j['totalPages'] as int,
      );
}

/// Simple id/label pair for dropdowns.
class Option {
  const Option(this.id, this.label, {this.subtitle});

  final int id;
  final String label;
  final String? subtitle;
}

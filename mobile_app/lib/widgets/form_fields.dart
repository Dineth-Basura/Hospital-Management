import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../core/utils/formatters.dart';

/// Lays out form fields in a responsive grid: 1 column on phones, [columns] on tablets and dialogs,
/// and up to [wideColumns] when the form has a lot of room (wide pages).
class FormGrid extends StatelessWidget {
  const FormGrid({super.key, required this.children, this.columns = 2, this.wideColumns = 3, this.spacing = 14});

  final List<Widget> children;
  final int columns;
  final int wideColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth < 480 ? 1 : (c.maxWidth >= 1000 && wideColumns > columns ? wideColumns : columns);
        final w = (c.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: children.map((child) {
            final full = child is FullWidth;
            return SizedBox(width: full ? c.maxWidth : w, child: full ? child.child : child);
          }).toList(),
        );
      });
}

class FullWidth extends StatelessWidget {
  const FullWidth(this.child, {super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class AppTextField extends StatelessWidget {
  const AppTextField({super.key, required this.controller, required this.label, this.validator, this.maxLines = 1,
      this.keyboardType, this.obscure = false, this.hint, this.prefixIcon, this.enabled = true, this.onChanged});

  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool obscure;
  final String? hint;
  final IconData? prefixIcon;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        validator: validator,
        maxLines: obscure ? 1 : maxLines,
        keyboardType: keyboardType,
        obscureText: obscure,
        enabled: enabled,
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 20),
          alignLabelWithHint: maxLines > 1,
        ),
      );
}

class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({super.key, required this.label, required this.value, required this.items, required this.onChanged,
      this.validator, this.itemLabel});

  final String label;
  final T? value;
  final List<T> items;
  final ValueChanged<T?> onChanged;
  final String? Function(T?)? validator;
  final String Function(T)? itemLabel;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        validator: validator,
        decoration: InputDecoration(labelText: label),
        items: items
            .map((e) => DropdownMenuItem<T>(
                value: e, child: Text(itemLabel != null ? itemLabel!(e) : Fmt.enumLabel('$e'), overflow: TextOverflow.ellipsis)))
            .toList(),
        onChanged: onChanged,
      );
}

/// Date entry that works the same on desktop and phones: type the date (DD/MM/YYYY or YYYY-MM-DD) or pick it
/// from the calendar button. With [birthDate] the calendar opens on year selection about 30 years back, and the
/// date must be in the past and at most 130 years ago.
class DateField extends StatefulWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.firstDate,
      this.lastDate, this.required = true, this.birthDate = false});

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final bool required;
  final bool birthDate;

  /// Parses DD/MM/YYYY, D-M-YYYY, DD.MM.YYYY or YYYY-MM-DD. Returns null for anything else or impossible dates.
  static DateTime? parse(String input) {
    final s = input.trim();
    int y, m, d;
    final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$').firstMatch(s);
    final dmy = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$').firstMatch(s);
    if (iso != null) {
      y = int.parse(iso[1]!);
      m = int.parse(iso[2]!);
      d = int.parse(iso[3]!);
    } else if (dmy != null) {
      d = int.parse(dmy[1]!);
      m = int.parse(dmy[2]!);
      y = int.parse(dmy[3]!);
    } else {
      return null;
    }
    final date = DateTime(y, m, d);
    return date.year == y && date.month == m && date.day == d ? date : null;
  }

  static String format(DateTime? d) => d == null ? '' : DateFormat('dd/MM/yyyy').format(d);

  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  late final TextEditingController _text = TextEditingController(text: DateField.format(widget.value));

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime get _first => _day(widget.firstDate ?? DateTime(1900));

  DateTime get _last {
    final now = DateTime.now();
    return _day(widget.lastDate ?? (widget.birthDate ? now : DateTime(now.year + 2, 12, 31)));
  }

  String get _name => widget.label.replaceAll('*', '').trim();

  @override
  void didUpdateWidget(covariant DateField old) {
    super.didUpdateWidget(old);
    // Reflect a value set by the parent (e.g. a form reset), but never overwrite what the user is typing.
    if (widget.value != old.value && DateField.parse(_text.text) != widget.value) {
      // After this frame: changing the text tells the form to rebuild, which is not allowed during a build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && DateField.parse(_text.text) != widget.value) _text.text = DateField.format(widget.value);
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool _inRange(DateTime d) => !d.isBefore(_first) && !d.isAfter(_last);

  String? _validate(String? input) {
    if (input == null || input.trim().isEmpty) return widget.required ? '$_name is required' : null;
    final d = DateField.parse(input);
    if (d == null) return 'Enter the date as DD/MM/YYYY';
    if (d.isAfter(_last)) {
      return widget.birthDate ? 'Date of birth cannot be in the future' : 'Choose a date on or before ${Fmt.date(_last)}';
    }
    if (d.isBefore(_first)) return 'Choose a date on or after ${Fmt.date(_first)}';
    if (widget.birthDate && DateTime.now().year - d.year > 130) return 'Please check the year';
    return null;
  }

  void _typed(String input) {
    final d = DateField.parse(input);
    if (d != null && _inRange(d) && d != widget.value) widget.onChanged(d);
  }

  Future<void> _pick() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    var initial = widget.value ?? DateField.parse(_text.text) ??
        (widget.birthDate ? DateTime(now.year - 30, now.month, now.day) : now);
    initial = _day(initial);
    if (initial.isAfter(_last)) initial = _last;
    if (initial.isBefore(_first)) initial = _first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _first,
      lastDate: _last,
      helpText: _name.toUpperCase(),
      initialEntryMode: DatePickerEntryMode.calendar,
      initialDatePickerMode: widget.birthDate && widget.value == null ? DatePickerMode.year : DatePickerMode.day,
    );
    if (picked == null || !mounted) return;
    _text.text = DateField.format(picked);
    widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: _text,
        keyboardType: TextInputType.datetime,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9/.\-]')), LengthLimitingTextInputFormatter(10)],
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: _validate,
        onChanged: _typed,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: 'DD/MM/YYYY',
          suffixIcon: IconButton(
            tooltip: 'Pick from calendar',
            icon: const Icon(Icons.calendar_month_rounded, size: 20),
            onPressed: _pick,
          ),
        ),
      );
}

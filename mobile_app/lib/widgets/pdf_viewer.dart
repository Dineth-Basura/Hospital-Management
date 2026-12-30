import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../core/theme/app_colors.dart';
import 'common.dart';

/// Navigator above every page; closed when the person is signed out.
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Shows a PDF inside the app, with buttons to share (or save) and print it.
Future<void> showPdf(String name, Future<Uint8List> Function(PdfPageFormat format) build) async {
  await rootNavigatorKey.currentState?.push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      appBar: AppBar(title: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
      body: PdfPreview(
        build: build,
        initialPageFormat: PdfPageFormat.a4,
        pdfFileName: name.toLowerCase().endsWith('.pdf') ? name : '$name.pdf',
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        loadingWidget: const LoadingView(),
        onError: (_, _) => const EmptyState(message: 'This PDF cannot be shown.', icon: Icons.picture_as_pdf_rounded),
        scrollViewDecoration: const BoxDecoration(color: AppColors.background),
        actionBarTheme: const PdfActionBarTheme(backgroundColor: AppColors.surface, iconColor: AppColors.primary),
      ),
    ),
  ));
}

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/browser_nav.dart';
import 'feedback.dart';

/// A PDF, PNG or JPG the user chose, already read into memory.
class PickedUpload {
  const PickedUpload(this.name, this.bytes);

  final String name;
  final Uint8List bytes;

  static const maxBytes = 10 * 1024 * 1024;

  bool get tooLarge => bytes.length > maxBytes;
}

/// "Choose file" button used wherever a PDF or picture is uploaded.
class UploadField extends StatelessWidget {
  const UploadField({super.key, required this.file, required this.onPicked, this.label = 'Choose PDF / PNG / JPG (max 10 MB)'});

  final PickedUpload? file;
  final ValueChanged<PickedUpload> onPicked;
  final String label;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          onPressed: () async {
            final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg']);
            if (f != null) onPicked(PickedUpload(f.name, await f.readAsBytes()));
          },
          icon: Icon(file == null ? Icons.attach_file_rounded : Icons.check_circle_rounded,
              color: file == null ? null : AppColors.success),
          label: Text(file == null ? label : '${file!.name} · ${(file!.bytes.length / 1024).round()} KB',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (file?.tooLarge ?? false)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('This file is larger than 10 MB.', style: TextStyle(color: AppColors.danger)),
          ),
      ]);
}

Future<void> saveBytes(String name, List<int> bytes, String contentType) =>
    FilePicker.saveFile(fileName: name, bytes: Uint8List.fromList(bytes), mimeType: contentType);

/// Shows a picture in a dialog and a PDF in a new browser tab (or saves it when that is not possible).
Future<void> previewFile(BuildContext context, {required String name, required String contentType,
    required Future<List<int>> Function() load}) async {
  try {
    final bytes = Uint8List.fromList(await load());
    if (!context.mounted) return;
    if (!contentType.startsWith('image/')) {
      if (!openFileInNewTab(bytes, contentType)) await saveBytes(name, bytes, contentType);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
              child: Row(children: [
                Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700))),
                IconButton(
                    tooltip: 'Download',
                    onPressed: () => saveBytes(name, bytes, contentType),
                    icon: const Icon(Icons.download_rounded)),
                IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
              ]),
            ),
            Flexible(
              child: InteractiveViewer(
                child: Image.memory(bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                        padding: EdgeInsets.all(40), child: Text('This picture cannot be shown. Download it to open it.'))),
              ),
            ),
          ]),
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

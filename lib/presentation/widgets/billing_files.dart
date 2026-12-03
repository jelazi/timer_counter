import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/invoice_archive_service.dart';
import '../../core/services/pocketbase_sync_service.dart';
import '../../core/services/report_generator.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/invoice_version_model.dart';
import '../../data/models/report_template_model.dart';
import '../../data/models/standalone_invoice_model.dart';
import 'billing_invoice_summary.dart';

bool canCreateInvoice(BuildContext context) => PlatformUtils.isDesktop || (PlatformUtils.isMobile && MediaQuery.sizeOf(context).shortestSide >= 600);

void showBillingError(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _openFile(BuildContext context, String name, Uint8List bytes) async {
  if (PlatformUtils.isDesktop) {
    final cache = await getTemporaryDirectory();
    final directory = await cache.createTemp('billing-');
    final file = await File('${directory.path}${Platform.pathSeparator}$name').writeAsBytes(bytes);
    if (!await launchUrl(Uri.file(file.path))) throw StateError(name);
    return;
  }
  if (!context.mounted) return;
  var reportedError = false;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(name)),
        body: _isCsv(name)
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(child: SelectableText(utf8.decode(bytes, allowMalformed: true))),
              )
            : PdfPreview(
                build: (_) => bytes,
                useActions: false,
                canDebug: false,
                onError: (context, _) {
                  if (!reportedError) {
                    reportedError = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) showBillingError(context, billingText('file_error'));
                    });
                  }
                  return Center(child: Text(billingText('file_error')));
                },
              ),
      ),
    ),
  );
}

bool _isCsv(String name) => name.toLowerCase().endsWith('.csv');

Future<Uint8List?> _readVersionFile(BuildContext context, InvoiceVersionModel version, String name) async {
  if (name.isEmpty || name.contains(RegExp(r'[/\\]')) || name == '.' || name == '..') throw ArgumentError.value(name);
  final sync = context.read<PocketBaseSyncService?>();
  Uint8List? bytes;
  try {
    bytes = await PocketBaseSyncService.readVersionFileLocally(version, name);
  } on FileSystemException {
    // The local archive may be on a disconnected drive.
  }
  return bytes ?? await sync?.downloadInvoiceVersionFile(version, name);
}

Future<void> _shareFile(String name, Uint8List bytes, Rect? origin) async {
  if (Platform.isLinux) {
    await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
    return;
  }
  final mimeType = _isCsv(name) ? 'text/csv' : 'application/pdf';
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, name: name, mimeType: mimeType)],
      fileNameOverrides: [name],
      sharePositionOrigin: origin,
    ),
  );
}

class BillingVersionFileTile extends StatefulWidget {
  final InvoiceVersionModel version;
  final String name;

  const BillingVersionFileTile({super.key, required this.version, required this.name});

  @override
  State<BillingVersionFileTile> createState() => _BillingVersionFileTileState();
}

class _BillingVersionFileTileState extends State<BillingVersionFileTile> {
  bool _loading = false;

  Future<void> _useFile(BuildContext anchor, {required bool share}) async {
    if (_loading) return;
    final box = anchor.findRenderObject();
    final origin = box is RenderBox ? box.localToGlobal(Offset.zero) & box.size : null;
    final name = widget.name;
    setState(() => _loading = true);
    try {
      final bytes = await _readVersionFile(context, widget.version, name);
      if (!mounted) return;
      if (bytes == null) {
        showBillingError(context, billingText('file_unavailable'));
      } else if (share) {
        await _shareFile(name, bytes, origin);
      } else {
        await _openFile(context, name, bytes);
      }
    } catch (_) {
      if (mounted) showBillingError(context, billingText('file_error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(_isCsv(widget.name) ? Icons.table_chart_outlined : Icons.picture_as_pdf_outlined),
      title: Text(widget.name),
      trailing: _loading
          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(icon: const Icon(Icons.visibility_outlined), tooltip: billingText('view_file'), onPressed: () => _useFile(context, share: false)),
                Builder(
                  builder: (anchor) => IconButton(
                    icon: Icon(Platform.isLinux ? Icons.save_alt_outlined : Icons.share_outlined),
                    tooltip: billingText(Platform.isLinux ? 'save_file_copy' : 'share_file'),
                    onPressed: () => _useFile(anchor, share: true),
                  ),
                ),
              ],
            ),
    );
  }
}

Future<GeneratedFile> _renderInvoicePdf(BuildContext context, StandaloneInvoiceModel invoice) async {
  final files = await context.read<InvoiceArchiveService>().renderFiles(invoice.copyWith(attachmentTemplateIds: const []));
  return files.first;
}

class BillingPdfPreviewButton extends StatelessWidget {
  final StandaloneInvoiceModel invoice;
  final bool enabled;

  const BillingPdfPreviewButton({super.key, required this.invoice, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return _BillingPreviewButton(label: billingText('preview_pdf'), enabled: enabled, load: (context) => _renderInvoicePdf(context, invoice));
  }
}

class BillingInvoicePreviewButton extends StatelessWidget {
  final StandaloneInvoiceModel invoice;
  final List<InvoiceVersionModel> versions;
  final bool enabled;

  const BillingInvoicePreviewButton({super.key, required this.invoice, required this.versions, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final archived = versions.isNotEmpty || invoice.currentVersion > 0;
    return _BillingPreviewButton(
      tooltip: billingText('view_invoice'),
      enabled: enabled,
      errorKey: archived ? 'file_error' : 'preview_error',
      load: (context) async {
        if (!archived) return _renderInvoicePdf(context, invoice);
        // Cancellation records have no files of their own.
        final version = versions.reversed.where((version) => version.fileNames.isNotEmpty).firstOrNull;
        if (version == null) return null;
        final name = version.fileNames.first;
        final bytes = await _readVersionFile(context, version, name);
        return bytes == null ? null : GeneratedFile(name, bytes);
      },
    );
  }
}

class BillingReportPreviewButton extends StatelessWidget {
  final StandaloneInvoiceModel invoice;
  final ReportTemplateModel template;
  final bool enabled;

  const BillingReportPreviewButton({super.key, required this.invoice, required this.template, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final reportInvoice = invoice.copyWith(attachmentTemplateIds: [template.id]);
    final problem = billingAttachmentProblem(reportInvoice, [template]);
    return _BillingPreviewButton(
      tooltip: billingText('view_report'),
      enabled: enabled,
      unavailableMessage: problem ?? billingText('preview_error'),
      load: (context) async {
        if (problem != null) return null;
        final files = await context.read<InvoiceArchiveService>().renderFiles(reportInvoice);
        return files.skip(1).firstOrNull;
      },
    );
  }
}

class _BillingPreviewButton extends StatefulWidget {
  final Future<GeneratedFile?> Function(BuildContext context) load;
  final String? label;
  final String? tooltip;
  final String errorKey;
  final String? unavailableMessage;
  final bool enabled;

  const _BillingPreviewButton({required this.load, required this.enabled, this.label, this.tooltip, this.errorKey = 'preview_error', this.unavailableMessage});

  @override
  State<_BillingPreviewButton> createState() => _BillingPreviewButtonState();
}

class _BillingPreviewButtonState extends State<_BillingPreviewButton> {
  bool _loading = false;

  Future<void> _preview() async {
    if (_loading) return;
    final error = billingText(widget.errorKey);
    final unavailable = widget.unavailableMessage ?? billingText('file_unavailable');
    setState(() => _loading = true);
    try {
      final file = await widget.load(context);
      if (!mounted) return;
      if (file == null) {
        showBillingError(context, unavailable);
      } else {
        await _openFile(context, file.fileName, file.bytes);
      }
    } catch (_) {
      if (mounted) showBillingError(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.enabled && !_loading ? _preview : null;
    const progress = SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2));
    if (widget.label case final label?) {
      return OutlinedButton.icon(onPressed: onPressed, icon: _loading ? progress : const Icon(Icons.picture_as_pdf_outlined), label: Text(label));
    }
    return IconButton(onPressed: onPressed, tooltip: widget.tooltip, icon: _loading ? progress : const Icon(Icons.visibility_outlined));
  }
}

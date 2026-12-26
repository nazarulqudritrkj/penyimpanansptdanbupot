import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/tax_utils.dart';
import '../../core/utils/web_download_helper.dart';

class PreviewDialog extends StatefulWidget {
  final TaxDocument document;

  const PreviewDialog({super.key, required this.document});

  @override
  State<PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<PreviewDialog> {
  String? _signedUrl;
  Uint8List? _bytes;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data =
          await context.read<AppController>().getPreviewData(widget.document);
      if (mounted) {
        setState(() {
          _signedUrl = data.signedUrl;
          _bytes = data.bytes;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.document;

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            doc.isPdf
                ? Icons.picture_as_pdf_rounded
                : doc.isImage
                    ? Icons.image_rounded
                    : Icons.description_rounded,
            color: AppTheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              doc.storedFileName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Metadata ringkas
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    _MetaItem('PT / WP', '${doc.companyName} (${doc.companyNpwp})'),
                    _MetaItem('Masa Pajak', doc.periodLabel),
                    _MetaItem('Kategori', doc.category.label),
                    _MetaItem('No. Dokumen', doc.documentNumber.isEmpty ? '-' : doc.documentNumber),
                    _MetaItem('Status Versi', doc.revisionLabel),
                    _MetaItem('DPP', TaxUtils.formatCurrency(doc.dppAmount)),
                    _MetaItem('PPh', TaxUtils.formatCurrency(doc.pphAmount)),
                    _MetaItem('Ukuran', TaxUtils.formatBytes(doc.fileSizeBytes)),
                    _MetaItem('Diunggah', '${doc.uploadedByEmail} • ${TaxUtils.formatDateTime(doc.createdAt)}'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(_error!, style: const TextStyle(color: AppTheme.statusEmpty))
              else if (doc.isImage && _bytes != null)
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      _bytes!,
                      fit: BoxFit.contain,
                      height: 360,
                    ),
                  ),
                )
              else if (doc.isImage && _signedUrl != null)
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      _signedUrl!,
                      fit: BoxFit.contain,
                      height: 360,
                    ),
                  ),
                )
              else if (_bytes != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    utf8.decode(_bytes!, allowMalformed: true),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppTheme.primarySoft.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_rounded,
                        size: 48,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Signed URL siap untuk pratinjau PDF di tab browser baru.',
                        textAlign: TextAlign.center,
                      ),
                      if (_signedUrl != null) ...[
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: () =>
                              WebDownloadHelper.openInNewTab(_signedUrl!),
                          icon: const Icon(Icons.open_in_new_rounded),
                          label: const Text('Buka PDF di Tab Baru'),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            await context.read<AppController>().downloadSingleDocument(doc);
          },
          icon: const Icon(Icons.download_rounded),
          label: const Text('Unduh File'),
        ),
      ],
    );
  }
}

class _MetaItem extends StatelessWidget {
  final String label;
  final String value;

  const _MetaItem(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 210,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

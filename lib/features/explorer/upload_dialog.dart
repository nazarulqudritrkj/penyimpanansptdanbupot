import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/config/app_config.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/tax_utils.dart';

class UploadDialog extends StatefulWidget {
  final String? initialCompanyId;
  final int? initialYear;
  final int? initialMonth;
  final TaxCategory? initialCategory;
  final TaxDocument? revisionOf;

  const UploadDialog({
    super.key,
    this.initialCompanyId,
    this.initialYear,
    this.initialMonth,
    this.initialCategory,
    this.revisionOf,
  });

  @override
  State<UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends State<UploadDialog> {
  String? _companyId;
  late int _taxYear;
  late int _periodMonth;
  late TaxCategory _category;
  late int _revisionNumber;

  final _taxTypeCtrl = TextEditingController();
  final _docNoCtrl = TextEditingController();
  final _dppCtrl = TextEditingController();
  final _pphCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  DateTime? _issueDate = DateTime.now();

  final List<({String name, Uint8List bytes})> _pickedFiles = [];
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ctrl = context.read<AppController>();
    final rev = widget.revisionOf;

    _companyId = rev?.companyId ??
        widget.initialCompanyId ??
        (ctrl.companies.isNotEmpty ? ctrl.companies.first.id : null);
    _taxYear = rev?.taxYear ?? widget.initialYear ?? DateTime.now().year;
    _periodMonth =
        rev?.periodMonth ?? widget.initialMonth ?? DateTime.now().month;
    _category = rev?.category ?? widget.initialCategory ?? TaxCategory.sptMasa;
    _revisionNumber = rev != null ? rev.revisionNumber + 1 : 0;

    if (rev != null) {
      _taxTypeCtrl.text = rev.taxType;
      _docNoCtrl.text = rev.documentNumber;
      _notesCtrl.text = 'Pembetulan dari ${rev.storedFileName}';
    }
  }

  @override
  void dispose() {
    _taxTypeCtrl.dispose();
    _docNoCtrl.dispose();
    _dppCtrl.dispose();
    _pphCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    setState(() => _error = null);
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: widget.revisionOf == null,
      withData: true,
      type: FileType.custom,
      allowedExtensions: AppConfig.allowedExtensions,
    );
    if (result == null || result.files.isEmpty) return;

    final added = <({String name, Uint8List bytes})>[];
    for (final f in result.files) {
      if (f.bytes == null) continue;
      if (f.size > AppConfig.maxFileSizeBytes) {
        setState(() {
          _error = 'File "${f.name}" melebihi batas 50 MB.';
        });
        continue;
      }
      added.add((name: f.name, bytes: f.bytes!));
    }

    if (added.isNotEmpty) {
      final firstSuggest = TaxUtils.suggestFromFileName(added.first.name);
      setState(() {
        _pickedFiles.addAll(added);
        if (widget.revisionOf == null) {
          if (firstSuggest.year != null) _taxYear = firstSuggest.year!;
          if (firstSuggest.month != null) _periodMonth = firstSuggest.month!;
          if (firstSuggest.category != null) _category = firstSuggest.category!;
        }
      });
    }
  }

  Future<void> _submit() async {
    final ctrl = context.read<AppController>();
    final company = ctrl.getCompanyById(_companyId);
    if (company == null) {
      setState(() => _error = 'Pilih PT / Wajib Pajak terlebih dahulu.');
      return;
    }
    if (_pickedFiles.isEmpty) {
      setState(() => _error = 'Pilih minimal 1 file untuk diunggah.');
      return;
    }

    setState(() {
      _uploading = true;
      _error = null;
    });

    try {
      final dpp = double.tryParse(_dppCtrl.text.replaceAll(RegExp(r'[^0-9.]'), ''));
      final pph = double.tryParse(_pphCtrl.text.replaceAll(RegExp(r'[^0-9.]'), ''));
      for (final f in _pickedFiles) {
        await ctrl.uploadDocument(
          company: company,
          taxYear: _taxYear,
          periodMonth: _periodMonth,
          category: _category,
          taxType: _taxTypeCtrl.text,
          documentNumber: _docNoCtrl.text,
          issueDate: _issueDate,
          dppAmount: dpp,
          pphAmount: pph,
          revisionNumber: _revisionNumber,
          parentDocumentId: widget.revisionOf?.parentDocumentId ?? widget.revisionOf?.id,
          originalFileName: f.name,
          bytes: f.bytes,
          notes: _notesCtrl.text,
        );
      }
      if (mounted) Navigator.pop(context, _pickedFiles.length);
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();
    final selectedCo = ctrl.getCompanyById(_companyId);
    final previewName = (selectedCo != null && _pickedFiles.isNotEmpty)
        ? TaxUtils.buildStandardizedFileName(
            company: selectedCo,
            taxYear: _taxYear,
            periodMonth: _periodMonth,
            category: _category,
            documentNumber: _docNoCtrl.text,
            originalFileName: _pickedFiles.first.name,
            revisionNumber: _revisionNumber,
          )
        : '[NPWP]_[PT]_$_taxYear-${_periodMonth.toString().padLeft(2, '0')}_${_category.fileCode}_[NoDok].pdf';

    return AlertDialog(
      title: Text(
        widget.revisionOf != null
            ? 'Unggah Pembetulan / Revisi Dokumen'
            : 'Upload Dokumen Pajak (Multi-File)',
      ),
      content: SizedBox(
        width: 580,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drop/picker area
              InkWell(
                onTap: _uploading ? null : _pickFiles,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.4),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.cloud_upload_outlined,
                        color: AppTheme.primary,
                        size: 36,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _pickedFiles.isEmpty
                            ? 'Klik untuk memilih file (PDF, ZIP, XLSX, CSV, JPG, PNG, WEBP)'
                            : '${_pickedFiles.length} file dipilih — klik untuk menambah',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Maks. 50 MB/file • Auto-suggest tahun, bulan & kategori dari nama file',
                        style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              if (_pickedFiles.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _pickedFiles.asMap().entries.map((entry) {
                    return Chip(
                      label: Text(
                        '${entry.value.name} (${TaxUtils.formatBytes(entry.value.bytes.length)})',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onDeleted: _uploading
                          ? null
                          : () => setState(() => _pickedFiles.removeAt(entry.key)),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 16),

              // Row 1: PT & Kategori
              Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: DropdownButtonFormField<String>(
                      initialValue: _companyId,
                      decoration: const InputDecoration(labelText: 'PT / Wajib Pajak'),
                      items: ctrl.companies
                          .map((c) => DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  c.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: widget.revisionOf != null
                          ? null
                          : (v) => setState(() => _companyId = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 5,
                    child: DropdownButtonFormField<TaxCategory>(
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                      items: TaxCategory.values
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c.label),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _category = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Row 2: Tahun, Bulan, Revisi
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _taxYear,
                      decoration: const InputDecoration(labelText: 'Tahun Pajak'),
                      items: List.generate(
                        10,
                        (i) => DateTime.now().year - i + 1,
                      )
                          .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _taxYear = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _periodMonth,
                      decoration: const InputDecoration(labelText: 'Masa Pajak'),
                      items: List.generate(12, (i) => i + 1)
                          .map((m) => DropdownMenuItem(
                                value: m,
                                child: Text(TaxUtils.monthLabel(m)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _periodMonth = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _revisionNumber,
                      decoration: const InputDecoration(labelText: 'Status Versi'),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('Normal')),
                        DropdownMenuItem(value: 1, child: Text('Pembetulan ke-1')),
                        DropdownMenuItem(value: 2, child: Text('Pembetulan ke-2')),
                        DropdownMenuItem(value: 3, child: Text('Pembetulan ke-3')),
                        DropdownMenuItem(value: 4, child: Text('Pembetulan ke-4')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _revisionNumber = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Row 3: Jenis Pajak & No Dokumen
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _taxTypeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Jenis Pajak',
                        hintText: 'cth. PPh 23 Jasa',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _docNoCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Nomor Bupot / SPT',
                        hintText: 'cth. BP23-001',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Row 4: DPP, PPh, Tanggal Terbit
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _dppCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Nilai DPP (Opsional)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _pphCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Nilai PPh (Opsional)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _issueDate ?? DateTime.now(),
                          firstDate: DateTime(2015),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() => _issueDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(TaxUtils.formatDate(_issueDate)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Catatan'),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primarySoft.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pratinjau Penamaan File Otomatis:',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      previewName,
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppTheme.statusEmpty,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _uploading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton.icon(
          onPressed: _uploading ? null : _submit,
          icon: _uploading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.upload_file_rounded),
          label: Text(_uploading ? 'Mengunggah...' : 'Upload Sekarang'),
        ),
      ],
    );
  }
}

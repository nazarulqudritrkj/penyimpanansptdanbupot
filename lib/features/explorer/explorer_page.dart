import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/tax_utils.dart';
import 'preview_dialog.dart';
import 'upload_dialog.dart';

class ExplorerPage extends StatefulWidget {
  const ExplorerPage({super.key});

  @override
  State<ExplorerPage> createState() => _ExplorerPageState();
}

class _ExplorerPageState extends State<ExplorerPage> {
  final _searchCtrl = TextEditingController();
  bool _zipping = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openUploadDialog({TaxDocument? revisionOf}) async {
    final ctrl = context.read<AppController>();
    final count = await showDialog<int>(
      context: context,
      builder: (_) => UploadDialog(
        initialCompanyId: ctrl.filterCompanyId,
        initialYear: ctrl.filterYear,
        initialMonth: ctrl.filterMonth,
        initialCategory: ctrl.filterCategory,
        revisionOf: revisionOf,
      ),
    );
    if (count != null && count > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count dokumen berhasil diunggah.')),
      );
    }
  }

  Future<void> _openZipDialog() async {
    final ctrl = context.read<AppController>();
    ZipCategoryGroup selectedGroup = ZipCategoryGroup.all;
    bool onlyLatest = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: const Text('Unduh Massal (.ZIP Terstruktur)'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ctrl.isDemoMode
                      ? 'Mode Demo: ZIP dibuat langsung di browser (client-side).'
                      : 'Arsip .ZIP terstruktur akan diunduh dari bucket `tax-vault` dan dikemas otomatis di browser.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<ZipCategoryGroup>(
                  initialValue: selectedGroup,
                  decoration: const InputDecoration(
                    labelText: 'Pilih Kategori Dokumen',
                  ),
                  items: ZipCategoryGroup.values
                      .map((g) => DropdownMenuItem(
                            value: g,
                            child: Text(g.label),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setStateDialog(() => selectedGroup = v);
                  },
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hanya versi terbaru (abaikan revisi lama)'),
                  value: onlyLatest,
                  onChanged: (v) =>
                      setStateDialog(() => onlyLatest = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.folder_zip_rounded),
              label: const Text('Buat & Unduh ZIP'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _zipping = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Menyiapkan arsip .ZIP terstruktur, mohon tunggu...'),
        duration: Duration(seconds: 4),
      ),
    );

    try {
      final res = await ctrl.downloadZip(
        companyId: ctrl.filterCompanyId,
        taxYear: ctrl.filterYear,
        periodMonth: ctrl.filterMonth,
        categoryGroup: selectedGroup,
        onlyLatest: onlyLatest,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.statusComplete,
            content: Text(
              'Berhasil mengunduh ${res.fileName} (${res.fileCount} file, ${TaxUtils.formatBytes(res.zipSizeBytes)}).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.statusEmpty,
            content: Text('Gagal mengunduh ZIP: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _zipping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();
    final docs = ctrl.filteredDocuments;
    final selectedCo = ctrl.getCompanyById(ctrl.filterCompanyId);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header + primary actions
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Explorer Arsip Pajak',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Hierarki wajib: PT → Tahun Pajak → Masa Pajak (01–12) → Kategori',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: docs.isEmpty ? null : ctrl.exportFilteredCsv,
                    icon: const Icon(Icons.table_view_rounded, size: 18),
                    label: const Text('Export CSV'),
                  ),
                  OutlinedButton.icon(
                    onPressed: (_zipping || ctrl.documents.isEmpty)
                        ? null
                        : _openZipDialog,
                    icon: _zipping
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.folder_zip_rounded, size: 18),
                    label: const Text('Unduh ZIP'),
                  ),
                  if (ctrl.canWrite)
                    ElevatedButton.icon(
                      onPressed: () => _openUploadDialog(),
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: const Text('Upload Dokumen'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Breadcrumb ala Google Drive
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  _Crumb(
                    icon: Icons.home_rounded,
                    label: 'Semua PT',
                    onTap: () => ctrl.resetFilters(),
                  ),
                  if (selectedCo != null) ...[
                    const Icon(Icons.chevron_right, size: 18, color: AppTheme.textMuted),
                    _Crumb(
                      label: selectedCo.name,
                      onTap: () => ctrl.navigateExplorer(companyId: selectedCo.id),
                    ),
                  ],
                  if (ctrl.filterYear != null) ...[
                    const Icon(Icons.chevron_right, size: 18, color: AppTheme.textMuted),
                    _Crumb(
                      label: 'Tahun ${ctrl.filterYear}',
                      onTap: () => ctrl.navigateExplorer(
                        companyId: ctrl.filterCompanyId,
                        year: ctrl.filterYear,
                      ),
                    ),
                  ],
                  if (ctrl.filterMonth != null) ...[
                    const Icon(Icons.chevron_right, size: 18, color: AppTheme.textMuted),
                    _Crumb(
                      label: TaxUtils.monthLabel(ctrl.filterMonth!),
                      onTap: () => ctrl.navigateExplorer(
                        companyId: ctrl.filterCompanyId,
                        year: ctrl.filterYear,
                        month: ctrl.filterMonth,
                      ),
                    ),
                  ],
                  if (ctrl.filterCategory != null) ...[
                    const Icon(Icons.chevron_right, size: 18, color: AppTheme.textMuted),
                    _Crumb(label: ctrl.filterCategory!.label, onTap: null),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Filter bar
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => ctrl.setFilters(search: v),
                  decoration: const InputDecoration(
                    hintText: 'Cari file / No. Bupot / SPT...',
                    prefixIcon: Icon(Icons.search, size: 18),
                  ),
                ),
              ),
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<String?>(
                  initialValue: ctrl.filterCompanyId,
                  decoration: const InputDecoration(labelText: 'PT / WP'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua PT')),
                    ...ctrl.companies.map((c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        )),
                  ],
                  onChanged: (v) => ctrl.setFilters(
                    companyId: v,
                    clearCompany: v == null,
                  ),
                ),
              ),
              SizedBox(
                width: 125,
                child: DropdownButtonFormField<int?>(
                  initialValue: ctrl.filterYear,
                  decoration: const InputDecoration(labelText: 'Tahun'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua')),
                    ...ctrl.availableYears
                        .map((y) => DropdownMenuItem(value: y, child: Text('$y'))),
                  ],
                  onChanged: (v) => ctrl.setFilters(
                    year: v,
                    clearYear: v == null,
                  ),
                ),
              ),
              SizedBox(
                width: 155,
                child: DropdownButtonFormField<int?>(
                  initialValue: ctrl.filterMonth,
                  decoration: const InputDecoration(labelText: 'Masa Pajak'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua')),
                    ...List.generate(12, (i) => i + 1).map((m) => DropdownMenuItem(
                          value: m,
                          child: Text(TaxUtils.monthLabel(m)),
                        )),
                  ],
                  onChanged: (v) => ctrl.setFilters(
                    month: v,
                    clearMonth: v == null,
                  ),
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<TaxCategory?>(
                  initialValue: ctrl.filterCategory,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Semua')),
                    ...TaxCategory.values.map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(c.label),
                        )),
                  ],
                  onChanged: (v) => ctrl.setFilters(
                    category: v,
                    clearCategory: v == null,
                  ),
                ),
              ),
              FilterChip(
                label: const Text('Versi Terbaru'),
                selected: ctrl.showOnlyLatest,
                onSelected: (v) => ctrl.setFilters(onlyLatest: v),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Table
          Expanded(
            child: Card(
              child: docs.isEmpty
                  ? const Center(
                      child: Text(
                        'Tidak ada dokumen yang cocok dengan filter saat ini.',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          headingRowColor:
                              WidgetStateProperty.all(AppTheme.background),
                          columns: const [
                            DataColumn(label: Text('Nama File Standar')),
                            DataColumn(label: Text('PT / NPWP')),
                            DataColumn(label: Text('Masa')),
                            DataColumn(label: Text('Kategori')),
                            DataColumn(label: Text('No. Dokumen')),
                            DataColumn(label: Text('Revisi')),
                            DataColumn(label: Text('Ukuran')),
                            DataColumn(label: Text('Aksi')),
                          ],
                          rows: docs.map((doc) {
                            return DataRow(
                              cells: [
                                DataCell(
                                  SizedBox(
                                    width: 260,
                                    child: InkWell(
                                      onTap: () => showDialog(
                                        context: context,
                                        builder: (_) =>
                                            PreviewDialog(document: doc),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            doc.isPdf
                                                ? Icons.picture_as_pdf_rounded
                                                : doc.isImage
                                                    ? Icons.image_rounded
                                                    : Icons.insert_drive_file_rounded,
                                            size: 18,
                                            color: AppTheme.primary,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              doc.storedFileName,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.primaryDark,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        doc.companyName,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        doc.companyNpwp,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(Text(doc.periodLabel)),
                                DataCell(Text(doc.category.label)),
                                DataCell(
                                  Text(
                                    doc.documentNumber.isEmpty
                                        ? '-'
                                        : doc.documentNumber,
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: doc.revisionNumber == 0
                                          ? AppTheme.background
                                          : AppTheme.statusPartialSoft,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      doc.revisionLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: doc.revisionNumber == 0
                                            ? AppTheme.textSecondary
                                            : AppTheme.statusPartial,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(Text(TaxUtils.formatBytes(doc.fileSizeBytes))),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Preview',
                                        onPressed: () => showDialog(
                                          context: context,
                                          builder: (_) =>
                                              PreviewDialog(document: doc),
                                        ),
                                        icon: const Icon(Icons.visibility_outlined, size: 19),
                                      ),
                                      IconButton(
                                        tooltip: 'Unduh File',
                                        onPressed: () =>
                                            ctrl.downloadSingleDocument(doc),
                                        icon: const Icon(Icons.download_rounded, size: 19),
                                      ),
                                      if (ctrl.canWrite)
                                        IconButton(
                                          tooltip: 'Unggah Pembetulan',
                                          onPressed: () =>
                                              _openUploadDialog(revisionOf: doc),
                                          icon: const Icon(Icons.history_edu_rounded, size: 19),
                                        ),
                                      if (ctrl.isAdmin)
                                        IconButton(
                                          tooltip: 'Hapus',
                                          onPressed: () async {
                                            final ok = await showDialog<bool>(
                                              context: context,
                                              builder: (ctx) => AlertDialog(
                                                title: const Text('Hapus Dokumen?'),
                                                content: Text(
                                                  'Hapus "${doc.storedFileName}" dari arsip aktif?',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(ctx, false),
                                                    child: const Text('Batal'),
                                                  ),
                                                  ElevatedButton(
                                                    onPressed: () =>
                                                        Navigator.pop(ctx, true),
                                                    child: const Text('Hapus'),
                                                  ),
                                                ],
                                              ),
                                            );
                                            if (ok == true) {
                                              await ctrl.deleteDocument(doc);
                                            }
                                          },
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 19,
                                            color: AppTheme.statusEmpty,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Crumb extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;

  const _Crumb({this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: AppTheme.primary),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: onTap == null ? FontWeight.bold : FontWeight.w500,
                color: onTap == null ? AppTheme.textPrimary : AppTheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

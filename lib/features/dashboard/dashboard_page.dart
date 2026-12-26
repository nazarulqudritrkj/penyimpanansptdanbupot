import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/tax_utils.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();
    final year = ctrl.checklistYear;
    final matrix = ctrl.getCompletenessMatrix(year);

    final activeCompanies = ctrl.companies.where((c) => c.isActive).length;
    final totalDocs = ctrl.documents.length;
    final totalSize = ctrl.documents.fold<int>(0, (s, d) => s + d.fileSizeBytes);
    final completeCells =
        matrix.where((e) => e.status == CompletenessStatus.lengkap).length;
    final partialCells =
        matrix.where((e) => e.status == CompletenessStatus.kurang).length;
    final emptyCells =
        matrix.where((e) => e.status == CompletenessStatus.kosong).length;
    final recentDocs = ctrl.documents.take(6).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Dashboard Ringkasan Pajak',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    'Pantau kelengkapan SPT & Bukti Potong seluruh Wajib Pajak tahun $year.',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 130,
                    child: DropdownButtonFormField<int>(
                      initialValue: ctrl.availableYears.contains(year)
                          ? year
                          : ctrl.availableYears.first,
                      decoration: const InputDecoration(labelText: 'Tahun Pajak'),
                      items: ctrl.availableYears
                          .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                          .toList(),
                      onChanged: (y) {
                        if (y != null) ctrl.setChecklistYear(y);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: () => ctrl.setNavIndex(1),
                    icon: const Icon(Icons.folder_open_rounded),
                    label: const Text('Buka Explorer'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Stat cards
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 960
                  ? 4
                  : constraints.maxWidth >= 600
                      ? 2
                      : 1;
              final itemWidth = (constraints.maxWidth - (16 * (cols - 1))) / cols;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _StatCard(
                    width: itemWidth,
                    title: 'Total PT Aktif',
                    value: '$activeCompanies',
                    subtitle: '${ctrl.companies.length} master WP terdaftar',
                    icon: Icons.business_rounded,
                    color: AppTheme.primary,
                    bgColor: AppTheme.primarySoft,
                  ),
                  _StatCard(
                    width: itemWidth,
                    title: 'Total Dokumen',
                    value: '$totalDocs',
                    subtitle: 'Ukuran arsip ${TaxUtils.formatBytes(totalSize)}',
                    icon: Icons.description_rounded,
                    color: const Color(0xFF0284C7),
                    bgColor: const Color(0xFFE0F2FE),
                  ),
                  _StatCard(
                    width: itemWidth,
                    title: 'Masa Lengkap ($year)',
                    value: '$completeCells',
                    subtitle: '$partialCells kurang • $emptyCells kosong',
                    icon: Icons.verified_rounded,
                    color: AppTheme.statusComplete,
                    bgColor: AppTheme.statusCompleteSoft,
                  ),
                  _StatCard(
                    width: itemWidth,
                    title: 'Aktivitas Tercatat',
                    value: '${ctrl.auditLogs.length}',
                    subtitle: 'Log upload, unduh & ZIP',
                    icon: Icons.history_rounded,
                    color: const Color(0xFF7C3AED),
                    bgColor: const Color(0xFFEDE9FE),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),

          // Kelengkapan per bulan ringkas + upload terbaru
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 980;
              final completenessCard = _MonthlyCompletenessCard(
                year: year,
                matrix: matrix,
                onOpenChecklist: () => ctrl.setNavIndex(3),
              );
              final recentCard = _RecentUploadsCard(
                docs: recentDocs,
                onOpenDoc: (doc) => ctrl.navigateExplorer(
                  companyId: doc.companyId,
                  year: doc.taxYear,
                  month: doc.periodMonth,
                  category: doc.category,
                ),
              );

              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: completenessCard),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: recentCard),
                  ],
                );
              }
              return Column(
                children: [
                  completenessCard,
                  const SizedBox(height: 16),
                  recentCard,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final double width;
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Color bgColor;

  const _StatCard({
    required this.width,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthlyCompletenessCard extends StatelessWidget {
  final int year;
  final List<MonthCompleteness> matrix;
  final VoidCallback onOpenChecklist;

  const _MonthlyCompletenessCard({
    required this.year,
    required this.matrix,
    required this.onOpenChecklist,
  });

  @override
  Widget build(BuildContext context) {
    final months = List.generate(12, (i) => i + 1);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Kelengkapan Dokumen per Bulan ($year)',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton(
                  onPressed: onOpenChecklist,
                  child: const Text('Lihat Matriks PT'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Wrap(
              spacing: 16,
              children: [
                _LegendDot(color: AppTheme.statusComplete, label: 'Lengkap (SPT + Bupot)'),
                _LegendDot(color: AppTheme.statusPartial, label: 'Kurang'),
                _LegendDot(color: AppTheme.statusEmpty, label: 'Kosong'),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: months.map((m) {
                final cells = matrix.where((e) => e.month == m).toList();
                final complete =
                    cells.where((e) => e.status == CompletenessStatus.lengkap).length;
                final partial =
                    cells.where((e) => e.status == CompletenessStatus.kurang).length;
                final empty =
                    cells.where((e) => e.status == CompletenessStatus.kosong).length;
                final total = cells.length;

                final Color badgeColor = total == 0
                    ? AppTheme.textMuted
                    : complete == total
                        ? AppTheme.statusComplete
                        : (complete + partial) > 0
                            ? AppTheme.statusPartial
                            : AppTheme.statusEmpty;

                return Container(
                  width: 112,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${m.toString().padLeft(2, '0')} ${TaxUtils.monthNamesShort[m - 1]}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: badgeColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'L:$complete  K:$partial  0:$empty',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
      ],
    );
  }
}

class _RecentUploadsCard extends StatelessWidget {
  final List<TaxDocument> docs;
  final void Function(TaxDocument doc) onOpenDoc;

  const _RecentUploadsCard({
    required this.docs,
    required this.onOpenDoc,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Aktivitas Upload Terbaru',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (docs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Belum ada dokumen diunggah.',
                    style: TextStyle(color: AppTheme.textMuted),
                  ),
                ),
              )
            else
              ...docs.map((doc) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      doc.isPdf
                          ? Icons.picture_as_pdf_rounded
                          : doc.isImage
                              ? Icons.image_rounded
                              : Icons.insert_drive_file_rounded,
                      color: AppTheme.primary,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    doc.storedFileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${doc.companyName} • ${doc.periodLabel} • ${doc.category.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Text(
                    TaxUtils.formatDate(doc.createdAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  onTap: () => onOpenDoc(doc),
                );
              }),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/tax_utils.dart';

class ChecklistPage extends StatelessWidget {
  const ChecklistPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();
    final year = ctrl.checklistYear;
    final matrix = ctrl.getCompletenessMatrix(year);
    final activeCompanies = ctrl.companies.where((c) => c.isActive).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return Padding(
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
                  Text(
                    'Checklist Kelengkapan Bulanan ($year)',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'Klik sel bulan untuk langsung membuka atau mengunggah dokumen masa tersebut.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
              SizedBox(
                width: 140,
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
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Card(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SingleChildScrollView(
                  child: DataTable(
                    headingRowColor:
                        WidgetStateProperty.all(AppTheme.background),
                    columnSpacing: 14,
                    columns: [
                      const DataColumn(label: Text('Perusahaan / NPWP')),
                      ...List.generate(
                        12,
                        (i) => DataColumn(
                          label: Text(
                            TaxUtils.monthNamesShort[i],
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                    rows: activeCompanies.map((c) {
                      return DataRow(
                        cells: [
                          DataCell(
                            SizedBox(
                              width: 210,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    c.npwp,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          ...List.generate(12, (i) {
                            final month = i + 1;
                            final cell = matrix.firstWhere(
                              (e) => e.companyId == c.id && e.month == month,
                            );
                            final (bg, fg, label) = switch (cell.status) {
                              CompletenessStatus.lengkap => (
                                  AppTheme.statusCompleteSoft,
                                  AppTheme.statusComplete,
                                  '✓ ${cell.totalFiles}',
                                ),
                              CompletenessStatus.kurang => (
                                  AppTheme.statusPartialSoft,
                                  AppTheme.statusPartial,
                                  '! ${cell.totalFiles}',
                                ),
                              CompletenessStatus.kosong => (
                                  AppTheme.statusEmptySoft,
                                  AppTheme.statusEmpty,
                                  '-',
                                ),
                            };
                            return DataCell(
                              Tooltip(
                                message:
                                    '${c.name} — ${TaxUtils.monthLabel(month)}\n'
                                    'SPT: ${cell.hasSpt ? "Ada" : "Belum"} | '
                                    'Bupot: ${cell.hasBupot ? "Ada" : "Belum"}\n'
                                    'Total: ${cell.totalFiles} file',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => ctrl.navigateExplorer(
                                    companyId: c.id,
                                    year: year,
                                    month: month,
                                  ),
                                  child: Container(
                                    width: 48,
                                    height: 32,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: bg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      label,
                                      style: TextStyle(
                                        color: fg,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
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

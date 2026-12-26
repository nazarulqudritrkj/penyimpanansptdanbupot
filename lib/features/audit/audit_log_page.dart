import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/tax_utils.dart';

class AuditLogPage extends StatelessWidget {
  const AuditLogPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Audit Log & Riwayat Aktivitas',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Jejak siapa yang mengunggah, mengunduh, menghapus, atau mengekspor ZIP.',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Card(
              child: ctrl.auditLogs.isEmpty
                  ? const Center(
                      child: Text(
                        'Belum ada riwayat aktivitas.',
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
                            DataColumn(label: Text('Waktu')),
                            DataColumn(label: Text('Pengguna')),
                            DataColumn(label: Text('Aktivitas')),
                            DataColumn(label: Text('Jumlah File')),
                            DataColumn(label: Text('Target / Path')),
                          ],
                          rows: ctrl.auditLogs.map((log) {
                            final color = switch (log.action) {
                              AuditAction.upload => AppTheme.statusComplete,
                              AuditAction.downloadZip => const Color(0xFF7C3AED),
                              AuditAction.delete => AppTheme.statusEmpty,
                              _ => const Color(0xFF0284C7),
                            };
                            return DataRow(
                              cells: [
                                DataCell(Text(TaxUtils.formatDateTime(log.createdAt))),
                                DataCell(Text(log.userEmail)),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      log.action.label,
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(Text('${log.fileCount}')),
                                DataCell(
                                  SizedBox(
                                    width: 340,
                                    child: Text(
                                      log.targetPath,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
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

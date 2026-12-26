import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/tax_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_theme.dart';

class CompaniesPage extends StatefulWidget {
  const CompaniesPage({super.key});

  @override
  State<CompaniesPage> createState() => _CompaniesPageState();
}

class _CompaniesPageState extends State<CompaniesPage> {
  String _search = '';

  Future<void> _openCompanyDialog({Company? company}) async {
    final npwpCtrl = TextEditingController(text: company?.npwp ?? '');
    final nameCtrl = TextEditingController(text: company?.name ?? '');
    final picCtrl = TextEditingController(text: company?.picName ?? '');
    final notesCtrl = TextEditingController(text: company?.notes ?? '');
    bool isActive = company?.isActive ?? true;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: Text(company == null ? 'Tambah Master PT / WP' : 'Edit PT / WP'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: npwpCtrl,
                    decoration: const InputDecoration(
                      labelText: 'NPWP',
                      hintText: '01.234.567.8-012.000',
                    ),
                    validator: (v) =>
                        (v == null || v.replaceAll(RegExp(r'\D'), '').length < 15)
                            ? 'NPWP minimal 15 digit'
                            : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama PT / Wajib Pajak',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Nama PT wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: picCtrl,
                    decoration: const InputDecoration(labelText: 'Nama PIC'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Catatan'),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Status Aktif'),
                    value: isActive,
                    onChanged: (v) => setStateDialog(() => isActive = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      await context.read<AppController>().saveCompany(
            id: company?.id,
            npwp: npwpCtrl.text,
            name: nameCtrl.text,
            picName: picCtrl.text,
            notes: notesCtrl.text,
            isActive: isActive,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              company == null
                  ? 'Master PT berhasil ditambahkan.'
                  : 'Master PT berhasil diperbarui.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();
    final filtered = ctrl.companies.where((c) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          c.npwp.toLowerCase().contains(q) ||
          c.picName.toLowerCase().contains(q);
    }).toList();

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
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Master PT / Wajib Pajak',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Kelola daftar NPWP, status aktif, PIC, dan catatan pelaporan.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 240,
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: const InputDecoration(
                        hintText: 'Cari nama PT / NPWP / PIC...',
                        prefixIcon: Icon(Icons.search, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (ctrl.canWrite)
                    ElevatedButton.icon(
                      onPressed: () => _openCompanyDialog(),
                      icon: const Icon(Icons.add_business_rounded),
                      label: const Text('Tambah PT'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Card(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: MediaQuery.of(context).size.width - 310,
                  ),
                  child: DataTable(
                    headingRowColor:
                        WidgetStateProperty.all(AppTheme.background),
                    columns: const [
                      DataColumn(label: Text('Nama PT / WP')),
                      DataColumn(label: Text('NPWP')),
                      DataColumn(label: Text('PIC')),
                      DataColumn(label: Text('Jumlah File')),
                      DataColumn(label: Text('Status')),
                      DataColumn(label: Text('Catatan')),
                      DataColumn(label: Text('Aksi')),
                    ],
                    rows: filtered.map((c) {
                      final count = ctrl.documents
                          .where((d) => d.companyId == c.id)
                          .length;
                      return DataRow(
                        cells: [
                          DataCell(
                            Text(
                              c.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          DataCell(Text(c.npwp)),
                          DataCell(Text(c.picName.isEmpty ? '-' : c.picName)),
                          DataCell(Text('$count file')),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: c.isActive
                                    ? AppTheme.statusCompleteSoft
                                    : AppTheme.statusEmptySoft,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                c.isActive ? 'Aktif' : 'Non-Aktif',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: c.isActive
                                      ? AppTheme.statusComplete
                                      : AppTheme.statusEmpty,
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            SizedBox(
                              width: 220,
                              child: Text(
                                c.notes.isEmpty ? '-' : c.notes,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Buka Folder PT',
                                  onPressed: () => ctrl.navigateExplorer(
                                    companyId: c.id,
                                  ),
                                  icon: const Icon(Icons.folder_open_rounded),
                                ),
                                if (ctrl.canWrite)
                                  IconButton(
                                    tooltip: 'Edit PT',
                                    onPressed: () =>
                                        _openCompanyDialog(company: c),
                                    icon: const Icon(Icons.edit_outlined),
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

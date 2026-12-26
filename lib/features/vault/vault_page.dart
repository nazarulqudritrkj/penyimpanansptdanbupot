import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/web_download_helper.dart';
import 'vault_models.dart';
import 'vault_service.dart';

class VaultPage extends StatefulWidget {
  const VaultPage({super.key});

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  late final VaultService _service;

  List<VaultCompany> _companies = [];
  List<VaultFolder> _folders = [];
  List<VaultFile> _files = [];

  VaultCompany? _selectedCompany;
  VaultFolder? _selectedFolder;
  VaultMonth _selectedMonth = kVaultMonths.first;

  bool _loading = true;
  bool _uploading = false;
  bool _zipping = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = VaultService(Supabase.instance.client);
    _loadCompanies();
  }

  List<VaultFile> get _currentMonthFiles =>
      _files.where((f) => f.monthKey == _selectedMonth.folderKey).toList();

  int _fileCountForMonth(VaultMonth month) =>
      _files.where((f) => f.monthKey == month.folderKey).length;

  Future<void> _loadCompanies({String? selectId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _service.fetchCompanies();
      VaultCompany? nextSelected;
      if (list.isNotEmpty) {
        final targetId = selectId ?? _selectedCompany?.id;
        nextSelected = list.firstWhere(
          (c) => c.id == targetId,
          orElse: () => list.first,
        );
      }
      setState(() {
        _companies = list;
        _selectedCompany = nextSelected;
      });
      if (nextSelected != null) {
        await _loadFolders(nextSelected.id);
      } else {
        setState(() {
          _folders = [];
          _selectedFolder = null;
          _files = [];
        });
      }
    } catch (e) {
      setState(() => _error = 'Gagal memuat data PT: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadFolders(String companyId, {String? selectFolderId}) async {
    try {
      final list = await _service.fetchFolders(companyId);
      VaultFolder? nextFolder;
      if (list.isNotEmpty) {
        final targetId = selectFolderId ?? _selectedFolder?.id;
        nextFolder = list.firstWhere(
          (f) => f.id == targetId,
          orElse: () => list.first,
        );
      }
      setState(() {
        _folders = list;
        _selectedFolder = nextFolder;
      });
      if (nextFolder != null) {
        await _loadFiles(nextFolder.id);
      } else {
        setState(() => _files = []);
      }
    } catch (e) {
      setState(() => _error = 'Gagal memuat folder: $e');
    }
  }

  Future<void> _loadFiles(String folderId) async {
    try {
      final list = await _service.fetchFiles(folderId);
      if (mounted) setState(() => _files = list);
    } catch (e) {
      setState(() => _error = 'Gagal memuat file: $e');
    }
  }

  Future<String?> _promptName({
    required String title,
    required String label,
    required String hint,
  }) async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(labelText: label, hintText: hint),
            onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty) return null;
    return result;
  }

  Future<void> _addCompany() async {
    final name = await _promptName(
      title: 'Tambah PT',
      label: 'Nama PT',
      hint: 'Contoh: PT Maju Jaya',
    );
    if (name == null) return;
    try {
      final created = await _service.createCompany(name);
      _showSnack('PT "$name" berhasil dibuat.');
      await _loadCompanies(selectId: created.id);
    } catch (e) {
      _showSnack('Gagal membuat PT: $e', isError: true);
    }
  }

  Future<void> _deleteCompany(VaultCompany company) async {
    final ok = await _confirmDelete(
      'Hapus PT "${company.name}"?',
      'Semua folder dan file di dalam PT ini akan ikut terhapus.',
    );
    if (!ok) return;
    try {
      await _service.deleteCompany(company);
      _showSnack('PT "${company.name}" dihapus.');
      await _loadCompanies();
    } catch (e) {
      _showSnack('Gagal menghapus PT: $e', isError: true);
    }
  }

  Future<void> _addFolder() async {
    final company = _selectedCompany;
    if (company == null) return;
    final name = await _promptName(
      title: 'Buat Folder di ${company.name}',
      label: 'Nama Folder',
      hint: 'Contoh: SPT 2026 / Bupot 2026',
    );
    if (name == null) return;
    try {
      final created = await _service.createFolder(
        companyId: company.id,
        name: name,
      );
      _showSnack('Folder "$name" (Jan–Des) berhasil dibuat.');
      await _loadFolders(company.id, selectFolderId: created.id);
    } catch (e) {
      _showSnack('Gagal membuat folder: $e', isError: true);
    }
  }

  Future<void> _deleteFolder(VaultFolder folder) async {
    final company = _selectedCompany;
    if (company == null) return;
    final ok = await _confirmDelete(
      'Hapus Folder "${folder.name}"?',
      'Semua file di seluruh bulan (Jan–Des) akan ikut terhapus.',
    );
    if (!ok) return;
    try {
      await _service.deleteFolder(folder);
      _showSnack('Folder "${folder.name}" dihapus.');
      await _loadFolders(company.id);
    } catch (e) {
      _showSnack('Gagal menghapus folder: $e', isError: true);
    }
  }

  Future<void> _uploadSingleFile() async {
    final company = _selectedCompany;
    final folder = _selectedFolder;
    if (company == null || folder == null) {
      _showSnack('Pilih PT dan buat/pilih folder terlebih dahulu.', isError: true);
      return;
    }

    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;

    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null) {
      _showSnack('Gagal membaca isi file.', isError: true);
      return;
    }

    setState(() => _uploading = true);
    try {
      await _service.uploadFile(
        company: company,
        folder: folder,
        month: _selectedMonth,
        fileName: file.name,
        bytes: bytes,
      );
      _showSnack(
        'File "${file.name}" diunggah ke ${folder.name} / ${_selectedMonth.label}.',
      );
      await _loadFiles(folder.id);
    } catch (e) {
      _showSnack('Upload gagal: $e', isError: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _downloadFolderZip() async {
    final company = _selectedCompany;
    final folder = _selectedFolder;
    if (company == null || folder == null) return;

    setState(() => _zipping = true);
    _showSnack('Menyiapkan file ZIP folder "${folder.name}"...');
    try {
      final count = await _service.downloadFolderAsZip(
        company: company,
        folder: folder,
        files: _files,
      );
      _showSnack('Berhasil mengunduh folder "${folder.name}" ($count file).');
    } catch (e) {
      _showSnack('Gagal mengunduh folder: $e', isError: true);
    } finally {
      if (mounted) setState(() => _zipping = false);
    }
  }

  Future<void> _downloadFile(VaultFile file) async {
    try {
      final url = await _service.createDownloadUrl(file);
      WebDownloadHelper.downloadFromUrl(url: url, fileName: file.fileName);
    } catch (e) {
      _showSnack('Gagal mengunduh file: $e', isError: true);
    }
  }

  Future<void> _deleteFile(VaultFile file) async {
    final folder = _selectedFolder;
    if (folder == null) return;
    final ok = await _confirmDelete(
      'Hapus File "${file.fileName}"?',
      'File akan dihapus permanen dari penyimpanan.',
    );
    if (!ok) return;
    try {
      await _service.deleteFile(file);
      _showSnack('File "${file.fileName}" dihapus.');
      await _loadFiles(folder.id);
    } catch (e) {
      _showSnack('Gagal menghapus file: $e', isError: true);
    }
  }

  Future<bool> _confirmDelete(String title, String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.statusEmpty),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppTheme.statusEmpty : AppTheme.statusComplete,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final monthFiles = _currentMonthFiles;

    return Scaffold(
      body: Row(
        children: [
          // Sidebar: Daftar Nama PT
          Container(
            width: 260,
            color: AppTheme.sidebarBg,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.folder_special_rounded,
                      color: Color(0xFF2DD4BF),
                      size: 26,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Penyimpanan PT',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _addCompany,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah PT'),
                ),
                const SizedBox(height: 14),
                const Text(
                  'DAFTAR PT',
                  style: TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _companies.isEmpty
                      ? const Center(
                          child: Text(
                            'Belum ada PT.\nKlik "Tambah PT".',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.sidebarText,
                              fontSize: 12,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _companies.length,
                          itemBuilder: (_, idx) {
                            final co = _companies[idx];
                            final selected = _selectedCompany?.id == co.id;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Material(
                                color: selected
                                    ? AppTheme.primary.withValues(alpha: 0.3)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                child: ListTile(
                                  dense: true,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  leading: Icon(
                                    Icons.business_rounded,
                                    color: selected
                                        ? const Color(0xFF5EEAD4)
                                        : AppTheme.sidebarText,
                                    size: 19,
                                  ),
                                  title: Text(
                                    co.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: selected
                                          ? Colors.white
                                          : AppTheme.sidebarText,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Hapus PT',
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 16,
                                      color: AppTheme.textMuted,
                                    ),
                                    onPressed: () => _deleteCompany(co),
                                  ),
                                  onTap: () {
                                    setState(() {
                                      _selectedCompany = co;
                                      _selectedFolder = null;
                                      _folders = [];
                                      _files = [];
                                    });
                                    _loadFolders(co.id);
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const Divider(color: Color(0xFF334155)),
                TextButton.icon(
                  onPressed: _loadCompanies,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: AppTheme.sidebarText,
                    size: 18,
                  ),
                  label: const Text(
                    'Muat Ulang',
                    style: TextStyle(color: AppTheme.sidebarText),
                  ),
                ),
              ],
            ),
          ),

          // Main Content: Folder -> Bulan (Jan–Des) -> File
          Expanded(
            child: Column(
              children: [
                if (_loading || _uploading || _zipping)
                  const LinearProgressIndicator(minHeight: 3),
                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: AppTheme.statusEmptySoft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 10,
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppTheme.statusEmpty,
                        fontSize: 13,
                      ),
                    ),
                  ),
                Expanded(
                  child: _selectedCompany == null
                      ? const Center(
                          child: Text(
                            'Silakan buat atau pilih Nama PT di sebelah kiri.',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 15,
                            ),
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Header PT + aksi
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
                                        _selectedCompany!.name,
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        _selectedFolder == null
                                            ? 'Pilih atau buat folder terlebih dahulu.'
                                            : 'Folder: ${_selectedFolder!.name}  ›  ${_selectedMonth.displayName}  (${_files.length} total file)',
                                        style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: _addFolder,
                                        icon: const Icon(
                                          Icons.create_new_folder_outlined,
                                        ),
                                        label: const Text('Buat Folder'),
                                      ),
                                      if (_selectedFolder != null)
                                        OutlinedButton.icon(
                                          onPressed: (_zipping || _files.isEmpty)
                                              ? null
                                              : _downloadFolderZip,
                                          icon: _zipping
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.folder_zip_rounded,
                                                ),
                                          label: Text(
                                            _zipping
                                                ? 'Mengemas ZIP...'
                                                : 'Unduh Folder ${_selectedFolder!.name}',
                                          ),
                                        ),
                                      ElevatedButton.icon(
                                        onPressed: (_selectedFolder == null ||
                                                _uploading)
                                            ? null
                                            : _uploadSingleFile,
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
                                        label: Text(
                                          _uploading
                                              ? 'Mengunggah...'
                                              : 'Upload ke ${_selectedMonth.label}',
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),

                              // Daftar Folder Utama (mis. SPT 2026)
                              const Text(
                                'Folder',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (_folders.isEmpty)
                                const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.folder_open_rounded,
                                          color: AppTheme.textMuted,
                                        ),
                                        SizedBox(width: 10),
                                        Text(
                                          'Belum ada folder. Klik "Buat Folder" untuk menambahkan.',
                                          style: TextStyle(
                                            color: AppTheme.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: _folders.map((f) {
                                    final active = _selectedFolder?.id == f.id;
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () {
                                        setState(() {
                                          _selectedFolder = f;
                                          _files = [];
                                        });
                                        _loadFiles(f.id);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: active
                                              ? AppTheme.primarySoft
                                              : AppTheme.surface,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                            color: active
                                                ? AppTheme.primary
                                                : AppTheme.border,
                                            width: active ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.folder_rounded,
                                              color: active
                                                  ? AppTheme.primary
                                                  : const Color(0xFFF59E0B),
                                              size: 20,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              f.name,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                color: active
                                                    ? AppTheme.primaryDark
                                                    : AppTheme.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            InkWell(
                                              onTap: () => _deleteFolder(f),
                                              child: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                                color: AppTheme.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),

                              // Subfolder Bulan Jan–Des di dalam folder aktif
                              if (_selectedFolder != null) ...[
                                const SizedBox(height: 18),
                                Text(
                                  'Folder Bulan di "${_selectedFolder!.name}" (Jan – Des)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: kVaultMonths.map((m) {
                                    final selected =
                                        _selectedMonth.number == m.number;
                                    final count = _fileCountForMonth(m);
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () =>
                                          setState(() => _selectedMonth = m),
                                      child: Container(
                                        width: 108,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? AppTheme.primary
                                              : AppTheme.surface,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                            color: selected
                                                ? AppTheme.primary
                                                : AppTheme.border,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.folder_outlined,
                                              size: 17,
                                              color: selected
                                                  ? Colors.white
                                                  : const Color(0xFFF59E0B),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                m.label,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: selected
                                                      ? Colors.white
                                                      : AppTheme.textPrimary,
                                                ),
                                              ),
                                            ),
                                            if (count > 0)
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: selected
                                                      ? Colors.white.withValues(
                                                          alpha: 0.25,
                                                        )
                                                      : AppTheme.primarySoft,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  '$count',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: selected
                                                        ? Colors.white
                                                        : AppTheme.primaryDark,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],

                              const SizedBox(height: 18),

                              // Daftar File di bulan aktif
                              Text(
                                _selectedFolder == null
                                    ? 'Daftar File'
                                    : 'File di ${_selectedFolder!.name} › ${_selectedMonth.displayName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: Card(
                                  child: _selectedFolder == null
                                      ? const Center(
                                          child: Text(
                                            'Pilih folder untuk melihat atau mengunggah file.',
                                            style: TextStyle(
                                              color: AppTheme.textMuted,
                                            ),
                                          ),
                                        )
                                      : monthFiles.isEmpty
                                          ? Center(
                                              child: Text(
                                                'Folder "${_selectedMonth.label}" masih kosong. Klik "Upload ke ${_selectedMonth.label}".',
                                                style: const TextStyle(
                                                  color: AppTheme.textMuted,
                                                ),
                                              ),
                                            )
                                          : ListView.separated(
                                              itemCount: monthFiles.length,
                                              separatorBuilder: (_, _) =>
                                                  const Divider(height: 1),
                                              itemBuilder: (_, idx) {
                                                final file = monthFiles[idx];
                                                return ListTile(
                                                  leading: const Icon(
                                                    Icons.insert_drive_file_rounded,
                                                    color: AppTheme.primary,
                                                  ),
                                                  title: Text(
                                                    file.fileName,
                                                    style: const TextStyle(
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  subtitle: Text(
                                                    '${VaultUtils.formatBytes(file.fileSizeBytes)} • ${dateFmt.format(file.createdAt.toLocal())}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  trailing: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      IconButton(
                                                        tooltip: 'Unduh File',
                                                        onPressed: () =>
                                                            _downloadFile(file),
                                                        icon: const Icon(
                                                          Icons.download_rounded,
                                                          color: AppTheme.primary,
                                                        ),
                                                      ),
                                                      IconButton(
                                                        tooltip: 'Hapus File',
                                                        onPressed: () =>
                                                            _deleteFile(file),
                                                        icon: const Icon(
                                                          Icons.delete_outline_rounded,
                                                          color: AppTheme.statusEmpty,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
                                            ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

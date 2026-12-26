import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../models/tax_models.dart';
import '../services/tax_repository.dart';
import '../services/zip_download_service.dart';
import '../utils/tax_utils.dart';
import '../utils/web_download_helper.dart';

class AppController extends ChangeNotifier {
  final TaxRepository _repo;
  final ZipDownloadService _zipService;
  final bool isDemoMode;

  bool isLoading = true;
  bool isBusy = false;
  String? errorMessage;
  String? statusMessage;

  UserProfile? currentUser;
  List<Company> companies = [];
  List<TaxDocument> documents = [];
  List<AuditLogEntry> auditLogs = [];

  // In-memory bytes untuk file yang diunggah saat mode Demo
  final Map<String, Uint8List> _demoFileBytes = {};

  // Navigation & Explorer Filters
  int selectedNavIndex = 0;
  int checklistYear = DateTime.now().year;

  String? filterCompanyId;
  int? filterYear;
  int? filterMonth;
  TaxCategory? filterCategory;
  String searchQuery = '';
  bool showOnlyLatest = false;

  AppController({
    SupabaseClient? supabaseClient,
    required this.isDemoMode,
  })  : _repo = TaxRepository(client: isDemoMode ? null : supabaseClient),
        _zipService = ZipDownloadService(
          client: isDemoMode ? null : supabaseClient,
        );

  bool get isAuthenticated => currentUser != null;
  bool get canWrite => currentUser?.role.canWrite ?? false;
  bool get isAdmin => currentUser?.role.isAdmin ?? false;

  Future<void> initialize() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    // Tanpa login/registrasi: langsung masuk dengan akses penuh workspace
    currentUser = const UserProfile(
      id: 'public-workspace',
      email: 'workspace@taxvault.local',
      fullName: 'Akses Langsung',
      role: AppRole.admin,
    );

    try {
      if (isDemoMode) {
        _seedDemoData();
      } else {
        await refreshAll();
      }
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
    AppRole demoRole = AppRole.admin,
  }) async {
    isBusy = true;
    errorMessage = null;
    notifyListeners();

    try {
      if (isDemoMode) {
        currentUser = UserProfile(
          id: 'demo-user',
          email: email.trim().isEmpty ? 'admin@taxvault.local' : email.trim(),
          fullName: demoRole.label,
          role: demoRole,
        );
        if (companies.isEmpty) _seedDemoData();
      } else {
        await Supabase.instance.client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
        currentUser = await _repo.fetchCurrentProfile();
        await refreshAll();
      }
    } catch (e) {
      errorMessage = 'Login gagal: $e';
      rethrow;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    if (!isDemoMode) {
      await Supabase.instance.client.auth.signOut();
    }
    currentUser = null;
    notifyListeners();
  }

  void switchDemoRole(AppRole role) {
    if (!isDemoMode || currentUser == null) return;
    currentUser = UserProfile(
      id: currentUser!.id,
      email: currentUser!.email,
      fullName: '${role.label} (Demo)',
      role: role,
    );
    notifyListeners();
  }

  Future<void> refreshAll() async {
    if (isDemoMode) {
      notifyListeners();
      return;
    }
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repo.fetchCompanies(),
        _repo.fetchDocuments(),
        _repo.fetchAuditLogs(),
      ]);
      companies = results[0] as List<Company>;
      documents = results[1] as List<TaxDocument>;
      auditLogs = results[2] as List<AuditLogEntry>;
    } catch (e) {
      errorMessage = 'Gagal memuat data: $e';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void setNavIndex(int index) {
    selectedNavIndex = index;
    notifyListeners();
  }

  void setChecklistYear(int year) {
    checklistYear = year;
    notifyListeners();
  }

  void navigateExplorer({
    String? companyId,
    int? year,
    int? month,
    TaxCategory? category,
    bool resetBelow = true,
  }) {
    filterCompanyId = companyId;
    filterYear = resetBelow && companyId == null ? null : year;
    filterMonth = resetBelow && year == null ? null : month;
    filterCategory = resetBelow && month == null ? null : category;
    selectedNavIndex = 1; // Explorer
    notifyListeners();
  }

  void setFilters({
    String? companyId,
    bool clearCompany = false,
    int? year,
    bool clearYear = false,
    int? month,
    bool clearMonth = false,
    TaxCategory? category,
    bool clearCategory = false,
    String? search,
    bool? onlyLatest,
  }) {
    if (clearCompany) {
      filterCompanyId = null;
    } else if (companyId != null) {
      filterCompanyId = companyId;
    }
    if (clearYear) {
      filterYear = null;
    } else if (year != null) {
      filterYear = year;
    }
    if (clearMonth) {
      filterMonth = null;
    } else if (month != null) {
      filterMonth = month;
    }
    if (clearCategory) {
      filterCategory = null;
    } else if (category != null) {
      filterCategory = category;
    }
    if (search != null) searchQuery = search;
    if (onlyLatest != null) showOnlyLatest = onlyLatest;
    notifyListeners();
  }

  void resetFilters() {
    filterCompanyId = null;
    filterYear = null;
    filterMonth = null;
    filterCategory = null;
    searchQuery = '';
    showOnlyLatest = false;
    notifyListeners();
  }

  List<int> get availableYears {
    final years = <int>{DateTime.now().year, DateTime.now().year - 1};
    for (final d in documents) {
      years.add(d.taxYear);
    }
    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    return sorted;
  }

  Company? getCompanyById(String? id) {
    if (id == null) return null;
    for (final c in companies) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<TaxDocument> get filteredDocuments {
    final q = searchQuery.trim().toLowerCase();
    return documents.where((d) {
      if (filterCompanyId != null && d.companyId != filterCompanyId) {
        return false;
      }
      if (filterYear != null && d.taxYear != filterYear) return false;
      if (filterMonth != null && d.periodMonth != filterMonth) return false;
      if (filterCategory != null && d.category != filterCategory) return false;
      if (showOnlyLatest && !d.isLatest) return false;
      if (q.isNotEmpty) {
        final hay =
            '${d.storedFileName} ${d.originalFileName} ${d.companyName} ${d.companyNpwp} ${d.documentNumber} ${d.taxType} ${d.category.label} ${d.notes}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  /// Matriks kelengkapan 12 bulan per PT aktif untuk `checklistYear`.
  List<MonthCompleteness> getCompletenessMatrix(int year) {
    final activeCompanies = companies.where((c) => c.isActive).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final list = <MonthCompleteness>[];
    for (final c in activeCompanies) {
      for (var m = 1; m <= 12; m++) {
        final docs = documents
            .where((d) =>
                d.companyId == c.id && d.taxYear == year && d.periodMonth == m)
            .toList();
        final hasSpt = docs.any((d) => d.category.isSpt);
        final hasBupot = docs.any((d) => d.category.isBupot);
        final status = docs.isEmpty
            ? CompletenessStatus.kosong
            : (hasSpt && hasBupot
                ? CompletenessStatus.lengkap
                : CompletenessStatus.kurang);
        list.add(
          MonthCompleteness(
            companyId: c.id,
            companyName: c.name,
            npwp: c.npwp,
            month: m,
            totalFiles: docs.length,
            hasSpt: hasSpt,
            hasBupot: hasBupot,
            status: status,
          ),
        );
      }
    }
    return list;
  }

  Future<void> saveCompany({
    String? id,
    required String npwp,
    required String name,
    required String picName,
    required String notes,
    required bool isActive,
  }) async {
    isBusy = true;
    notifyListeners();
    try {
      if (isDemoMode) {
        if (id == null) {
          final created = Company(
            id: 'co-${DateTime.now().microsecondsSinceEpoch}',
            npwp: npwp.trim(),
            name: name.trim(),
            picName: picName.trim(),
            notes: notes.trim(),
            isActive: isActive,
            createdAt: DateTime.now(),
          );
          companies = [...companies, created];
          _addDemoLog(AuditAction.companyCreate, created.id, created.name);
        } else {
          companies = companies.map((c) {
            if (c.id != id) return c;
            return Company(
              id: c.id,
              npwp: npwp.trim(),
              name: name.trim(),
              picName: picName.trim(),
              notes: notes.trim(),
              isActive: isActive,
              createdAt: c.createdAt,
            );
          }).toList();
          _addDemoLog(AuditAction.companyUpdate, id, name.trim());
        }
      } else {
        await _repo.upsertCompany(
          id: id,
          npwp: npwp,
          name: name,
          picName: picName,
          notes: notes,
          isActive: isActive,
        );
        await refreshAll();
      }
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<TaxDocument> uploadDocument({
    required Company company,
    required int taxYear,
    required int periodMonth,
    required TaxCategory category,
    required String taxType,
    required String documentNumber,
    DateTime? issueDate,
    double? dppAmount,
    double? pphAmount,
    int revisionNumber = 0,
    String? parentDocumentId,
    required String originalFileName,
    required Uint8List bytes,
    String notes = '',
  }) async {
    if (bytes.length > AppConfig.maxFileSizeBytes) {
      throw Exception('Ukuran file melebihi batas 50 MB.');
    }
    final ext = TaxUtils.extractExtension(originalFileName);
    if (!AppConfig.allowedExtensions.contains(ext)) {
      throw Exception('Ekstensi .$ext tidak diizinkan.');
    }

    if (isDemoMode) {
      final storedName = TaxUtils.buildStandardizedFileName(
        company: company,
        taxYear: taxYear,
        periodMonth: periodMonth,
        category: category,
        documentNumber: documentNumber,
        originalFileName: originalFileName,
        revisionNumber: revisionNumber,
      );
      final storagePath = TaxUtils.buildStoragePath(
        company: company,
        taxYear: taxYear,
        periodMonth: periodMonth,
        category: category,
        storedFileName: storedName,
      );
      final id = 'doc-${DateTime.now().microsecondsSinceEpoch}';
      final created = TaxDocument(
        id: id,
        companyId: company.id,
        companyName: company.name,
        companyNpwp: company.npwp,
        taxYear: taxYear,
        periodMonth: periodMonth,
        category: category,
        taxType: taxType.trim(),
        documentNumber: documentNumber.trim(),
        issueDate: issueDate,
        dppAmount: dppAmount,
        pphAmount: pphAmount,
        revisionNumber: revisionNumber,
        parentDocumentId: parentDocumentId,
        isLatest: true,
        originalFileName: originalFileName,
        storedFileName: storedName,
        storagePath: storagePath,
        mimeType: TaxUtils.guessMimeType(ext),
        fileExtension: ext,
        fileSizeBytes: bytes.length,
        notes: notes.trim(),
        uploadedByEmail: currentUser?.email ?? 'demo',
        createdAt: DateTime.now(),
      );
      _demoFileBytes[id] = bytes;

      // Tandai revisi sebelumnya tidak latest
      if (parentDocumentId != null) {
        documents = documents.map((d) {
          if (d.id == parentDocumentId || d.parentDocumentId == parentDocumentId) {
            return TaxDocument(
              id: d.id,
              companyId: d.companyId,
              companyName: d.companyName,
              companyNpwp: d.companyNpwp,
              taxYear: d.taxYear,
              periodMonth: d.periodMonth,
              category: d.category,
              taxType: d.taxType,
              documentNumber: d.documentNumber,
              issueDate: d.issueDate,
              dppAmount: d.dppAmount,
              pphAmount: d.pphAmount,
              revisionNumber: d.revisionNumber,
              parentDocumentId: d.parentDocumentId,
              isLatest: false,
              originalFileName: d.originalFileName,
              storedFileName: d.storedFileName,
              storagePath: d.storagePath,
              mimeType: d.mimeType,
              fileExtension: d.fileExtension,
              fileSizeBytes: d.fileSizeBytes,
              notes: d.notes,
              uploadedByEmail: d.uploadedByEmail,
              createdAt: d.createdAt,
            );
          }
          return d;
        }).toList();
      }

      documents = [created, ...documents];
      _addDemoLog(AuditAction.upload, company.id, storagePath,
          details: {'file_name': storedName, 'rev': revisionNumber});
      notifyListeners();
      return created;
    }

    final doc = await _repo.uploadDocument(
      company: company,
      taxYear: taxYear,
      periodMonth: periodMonth,
      category: category,
      taxType: taxType,
      documentNumber: documentNumber,
      issueDate: issueDate,
      dppAmount: dppAmount,
      pphAmount: pphAmount,
      revisionNumber: revisionNumber,
      parentDocumentId: parentDocumentId,
      originalFileName: originalFileName,
      bytes: bytes,
      notes: notes,
    );
    await refreshAll();
    return doc;
  }

  Future<void> deleteDocument(TaxDocument doc) async {
    if (isDemoMode) {
      documents = documents.where((d) => d.id != doc.id).toList();
      _demoFileBytes.remove(doc.id);
      _addDemoLog(AuditAction.delete, doc.companyId, doc.storagePath,
          details: {'file_name': doc.storedFileName});
      notifyListeners();
      return;
    }
    await _repo.softDeleteDocument(doc);
    await refreshAll();
  }

  Future<void> downloadSingleDocument(TaxDocument doc) async {
    if (isDemoMode) {
      final bytes = _demoFileBytes[doc.id] ??
          _zipService.buildDemoPlaceholderBytes(doc);
      WebDownloadHelper.downloadBytes(
        bytes: bytes,
        fileName: doc.storedFileName,
        mimeType: _demoFileBytes.containsKey(doc.id)
            ? doc.mimeType
            : 'text/plain',
      );
      _addDemoLog(AuditAction.download, doc.companyId, doc.storagePath,
          details: {'file_name': doc.storedFileName});
      notifyListeners();
      return;
    }
    final url = await _repo.createSignedDownloadUrl(doc, forDownload: true);
    WebDownloadHelper.downloadFromUrl(url: url, fileName: doc.storedFileName);
    await refreshAll();
  }

  Future<({String? signedUrl, Uint8List? bytes})> getPreviewData(
    TaxDocument doc,
  ) async {
    if (isDemoMode) {
      return (
        signedUrl: null,
        bytes: _demoFileBytes[doc.id] ??
            _zipService.buildDemoPlaceholderBytes(doc),
      );
    }
    final url = await _repo.createSignedDownloadUrl(doc, forDownload: false);
    return (signedUrl: url, bytes: null);
  }

  /// Unduh massal .ZIP: menggunakan Edge Function `create-tax-zip` saat Supabase live,
  /// dengan fallback client-side ZIP jika diinginkan atau saat mode Demo.
  Future<ZipDownloadResult> downloadZip({
    String? companyId,
    int? taxYear,
    int? periodMonth,
    ZipCategoryGroup categoryGroup = ZipCategoryGroup.all,
    List<TaxDocument>? specificDocs,
    bool onlyLatest = false,
    String? archiveName,
    bool preferClientZip = true,
  }) async {
    final baseName = archiveName ??
        _buildZipArchiveName(
          companyId: companyId,
          taxYear: taxYear,
          periodMonth: periodMonth,
          categoryGroup: categoryGroup,
        );

    if (isDemoMode || preferClientZip) {
      final targetDocs = specificDocs ??
          documents.where((d) {
            if (companyId != null && d.companyId != companyId) return false;
            if (taxYear != null && d.taxYear != taxYear) return false;
            if (periodMonth != null && d.periodMonth != periodMonth) {
              return false;
            }
            if (onlyLatest && !d.isLatest) return false;
            if (categoryGroup == ZipCategoryGroup.spt && !d.category.isSpt) {
              return false;
            }
            if (categoryGroup == ZipCategoryGroup.bupot && !d.category.isBupot) {
              return false;
            }
            if (categoryGroup == ZipCategoryGroup.lampiran &&
                d.category != TaxCategory.lampiran) {
              return false;
            }
            return true;
          }).toList();

      final result = await _zipService.buildAndDownloadClientZip(
        documents: targetDocs,
        archiveName: baseName,
        readFileBytes: (doc) async {
          if (isDemoMode) {
            return _demoFileBytes[doc.id] ??
                _zipService.buildDemoPlaceholderBytes(doc);
          }
          return await _repo.downloadFileBytes(doc);
        },
      );

      if (isDemoMode) {
        _addDemoLog(
          AuditAction.downloadZip,
          companyId,
          result.fileName,
          fileCount: result.fileCount,
          details: {'category_group': categoryGroup.value},
        );
        notifyListeners();
      } else {
        await _repo.writeAuditLog(
          action: AuditAction.downloadZip,
          companyId: companyId,
          targetPath: result.fileName,
          fileCount: result.fileCount,
          details: {'mode': 'client_zip', 'category_group': categoryGroup.value},
        );
        await refreshAll();
      }
      return result;
    }

    final result = await _zipService.requestServerZip(
      companyId: companyId,
      taxYear: taxYear,
      periodMonth: periodMonth,
      categoryGroup: categoryGroup,
      documentIds: specificDocs?.map((d) => d.id).toList(),
      onlyLatest: onlyLatest,
      archiveName: baseName,
    );
    await refreshAll();
    return result;
  }

  void exportFilteredCsv() {
    final csv = TaxUtils.buildDocumentsCsv(filteredDocuments);
    final bytes = Uint8List.fromList(utf8.encode(csv));
    final fileName =
        'Rekap_Dokumen_Pajak_${DateTime.now().toIso8601String().split('T').first}.csv';
    WebDownloadHelper.downloadBytes(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'text/csv;charset=utf-8',
    );
  }

  String _buildZipArchiveName({
    String? companyId,
    int? taxYear,
    int? periodMonth,
    required ZipCategoryGroup categoryGroup,
  }) {
    final parts = <String>['Arsip_Pajak'];
    final co = getCompanyById(companyId);
    if (co != null) parts.add(TaxUtils.sanitizeFileSegment(co.name, maxLength: 24));
    if (taxYear != null) parts.add('$taxYear');
    if (periodMonth != null) parts.add(periodMonth.toString().padLeft(2, '0'));
    if (categoryGroup != ZipCategoryGroup.all) parts.add(categoryGroup.value.toUpperCase());
    return parts.join('_');
  }

  void _addDemoLog(
    AuditAction action,
    String? companyId,
    String targetPath, {
    int fileCount = 1,
    Map<String, dynamic> details = const {},
  }) {
    auditLogs = [
      AuditLogEntry(
        id: 'log-${DateTime.now().microsecondsSinceEpoch}',
        userEmail: currentUser?.email ?? 'admin@taxvault.local',
        action: action,
        companyId: companyId,
        targetPath: targetPath,
        fileCount: fileCount,
        details: details,
        createdAt: DateTime.now(),
      ),
      ...auditLogs,
    ];
  }

  void _seedDemoData() {
    final now = DateTime.now();
    final year = now.year;

    final c1 = Company(
      id: 'co-1',
      npwp: '01.234.567.8-012.000',
      name: 'PT Maju Jaya Abadi',
      picName: 'Budi Santoso',
      notes: 'PKP Jakarta Selatan, laporan bulanan rutin tgl 20.',
      isActive: true,
      createdAt: now.subtract(const Duration(days: 120)),
    );
    final c2 = Company(
      id: 'co-2',
      npwp: '02.987.654.3-041.000',
      name: 'PT Nusantara Logistik',
      picName: 'Siti Rahma',
      notes: 'Fokus PPh 23 jasa ekspedisi & PPh 4(2) sewa gudang.',
      isActive: true,
      createdAt: now.subtract(const Duration(days: 90)),
    );
    final c3 = Company(
      id: 'co-3',
      npwp: '03.456.789.1-062.000',
      name: 'CV Karya Mandiri Sejahtera',
      picName: 'Andi Wijaya',
      notes: 'Klien UMKM, rekonsiliasi akhir tahun.',
      isActive: true,
      createdAt: now.subtract(const Duration(days: 60)),
    );
    companies = [c1, c2, c3];

    TaxDocument mkDoc({
      required String id,
      required Company co,
      required int month,
      required TaxCategory cat,
      required String taxType,
      required String noDok,
      required int size,
      int rev = 0,
      String? parentId,
      bool isLatest = true,
      double? dpp,
      double? pph,
      String ext = 'pdf',
      String notes = '',
      required int daysAgo,
    }) {
      final orig = '${cat.fileCode}_${year}_${month.toString().padLeft(2, '0')}_$noDok.$ext';
      final stored = TaxUtils.buildStandardizedFileName(
        company: co,
        taxYear: year,
        periodMonth: month,
        category: cat,
        documentNumber: noDok,
        originalFileName: orig,
        revisionNumber: rev,
      );
      return TaxDocument(
        id: id,
        companyId: co.id,
        companyName: co.name,
        companyNpwp: co.npwp,
        taxYear: year,
        periodMonth: month,
        category: cat,
        taxType: taxType,
        documentNumber: noDok,
        issueDate: DateTime(year, month, 18),
        dppAmount: dpp,
        pphAmount: pph,
        revisionNumber: rev,
        parentDocumentId: parentId,
        isLatest: isLatest,
        originalFileName: orig,
        storedFileName: stored,
        storagePath: TaxUtils.buildStoragePath(
          company: co,
          taxYear: year,
          periodMonth: month,
          category: cat,
          storedFileName: stored,
        ),
        mimeType: TaxUtils.guessMimeType(ext),
        fileExtension: ext,
        fileSizeBytes: size,
        notes: notes,
        uploadedByEmail: 'staff.pajak@taxvault.local',
        createdAt: now.subtract(Duration(days: daysAgo)),
      );
    }

    documents = [
      mkDoc(
        id: 'd-1',
        co: c1,
        month: 1,
        cat: TaxCategory.sptMasa,
        taxType: 'SPT Masa Unifikasi',
        noDok: 'BPE-00101',
        size: 482300,
        dpp: 125000000,
        pph: 2500000,
        isLatest: false,
        notes: 'Pelaporan Normal Januari',
        daysAgo: 45,
      ),
      mkDoc(
        id: 'd-2',
        co: c1,
        month: 1,
        cat: TaxCategory.sptMasa,
        taxType: 'SPT Masa Unifikasi',
        noDok: 'BPE-00101-P1',
        size: 512040,
        rev: 1,
        parentId: 'd-1',
        dpp: 132000000,
        pph: 2640000,
        notes: 'Pembetulan ke-1 karena tambahan invoice jasa IT',
        daysAgo: 32,
      ),
      mkDoc(
        id: 'd-3',
        co: c1,
        month: 1,
        cat: TaxCategory.bupotPph23,
        taxType: 'PPh 23 Jasa',
        noDok: 'BP23-2601-009',
        size: 215400,
        dpp: 45000000,
        pph: 900000,
        daysAgo: 30,
      ),
      mkDoc(
        id: 'd-4',
        co: c1,
        month: 2,
        cat: TaxCategory.sptMasa,
        taxType: 'SPT Masa PPh 21',
        noDok: 'BPE-00201',
        size: 389100,
        dpp: 210000000,
        pph: 11250000,
        daysAgo: 20,
      ),
      mkDoc(
        id: 'd-5',
        co: c1,
        month: 2,
        cat: TaxCategory.bupotPph21,
        taxType: 'PPh 21 Karyawan',
        noDok: 'BP21-2602-014',
        size: 194500,
        dpp: 210000000,
        pph: 11250000,
        daysAgo: 19,
      ),
      mkDoc(
        id: 'd-6',
        co: c1,
        month: 3,
        cat: TaxCategory.bupotPph23,
        taxType: 'PPh 23 Konsultan',
        noDok: 'BP23-2603-022',
        size: 241800,
        dpp: 30000000,
        pph: 600000,
        daysAgo: 5,
      ),
      mkDoc(
        id: 'd-7',
        co: c2,
        month: 1,
        cat: TaxCategory.sptMasa,
        taxType: 'SPT Masa Unifikasi',
        noDok: 'NL-BPE-0101',
        size: 405000,
        dpp: 88000000,
        pph: 1760000,
        daysAgo: 28,
      ),
      mkDoc(
        id: 'd-8',
        co: c2,
        month: 1,
        cat: TaxCategory.bupotPph4_2,
        taxType: 'PPh 4(2) Sewa Gudang',
        noDok: 'BP42-2601-003',
        size: 312000,
        dpp: 150000000,
        pph: 15000000,
        daysAgo: 27,
      ),
      mkDoc(
        id: 'd-9',
        co: c2,
        month: 2,
        cat: TaxCategory.lampiran,
        taxType: 'Rekap Faktur & Bukti Bayar',
        noDok: 'LAMP-2602-01',
        size: 184200,
        ext: 'xlsx',
        daysAgo: 12,
      ),
      mkDoc(
        id: 'd-10',
        co: c3,
        month: 1,
        cat: TaxCategory.sptTahunan,
        taxType: 'SPT Tahunan Badan',
        noDok: 'BPE-TAH-2025',
        size: 984200,
        dpp: 650000000,
        pph: 3250000,
        daysAgo: 3,
      ),
    ];

    auditLogs = [
      AuditLogEntry(
        id: 'log-1',
        userEmail: 'staff.pajak@taxvault.local',
        action: AuditAction.upload,
        companyId: c3.id,
        targetPath: documents.last.storagePath,
        details: {'file_name': documents.last.storedFileName},
        createdAt: now.subtract(const Duration(days: 3)),
      ),
      AuditLogEntry(
        id: 'log-2',
        userEmail: 'admin@taxvault.local',
        action: AuditAction.downloadZip,
        companyId: c1.id,
        targetPath: 'Arsip_Pajak_PT-Maju-Jaya-Abadi_$year-01.zip',
        fileCount: 3,
        details: {'category_group': 'all'},
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      AuditLogEntry(
        id: 'log-3',
        userEmail: 'staff.pajak@taxvault.local',
        action: AuditAction.upload,
        companyId: c1.id,
        targetPath: documents[5].storagePath,
        details: {'file_name': documents[5].storedFileName},
        createdAt: now.subtract(const Duration(hours: 8)),
      ),
    ];
  }
}

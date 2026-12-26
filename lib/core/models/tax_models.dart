enum AppRole {
  admin('admin', 'Admin'),
  staffPajak('staff_pajak', 'Staff Pajak'),
  viewer('viewer', 'Viewer (Read-Only)');

  final String dbValue;
  final String label;

  const AppRole(this.dbValue, this.label);

  bool get canWrite => this == AppRole.admin || this == AppRole.staffPajak;
  bool get isAdmin => this == AppRole.admin;

  static AppRole fromDb(String? value) {
    return AppRole.values.firstWhere(
      (r) => r.dbValue == value,
      orElse: () => AppRole.viewer,
    );
  }
}

enum TaxCategory {
  sptMasa('spt_masa', 'SPT Masa', 'SPT-MASA', true, false),
  sptTahunan('spt_tahunan', 'SPT Tahunan', 'SPT-TAHUNAN', true, false),
  bupotPph21('bupot_pph21', 'Bupot PPh 21', 'BUPOT-PPh21', false, true),
  bupotPph23('bupot_pph23', 'Bupot PPh 23', 'BUPOT-PPh23', false, true),
  bupotPph4_2('bupot_pph4_2', 'Bupot PPh 4(2)', 'BUPOT-PPh4-2', false, true),
  bupotPph15('bupot_pph15', 'Bupot PPh 15', 'BUPOT-PPh15', false, true),
  bupotPph26('bupot_pph26', 'Bupot PPh 26', 'BUPOT-PPh26', false, true),
  lampiran('lampiran', 'Lampiran', 'LAMPIRAN', false, false);

  final String dbValue;
  final String label;
  final String fileCode;
  final bool isSpt;
  final bool isBupot;

  const TaxCategory(
    this.dbValue,
    this.label,
    this.fileCode,
    this.isSpt,
    this.isBupot,
  );

  String get zipFolderName => switch (this) {
        TaxCategory.sptMasa => 'SPT_Masa',
        TaxCategory.sptTahunan => 'SPT_Tahunan',
        TaxCategory.bupotPph21 => 'Bupot_PPh21',
        TaxCategory.bupotPph23 => 'Bupot_PPh23',
        TaxCategory.bupotPph4_2 => 'Bupot_PPh4_2',
        TaxCategory.bupotPph15 => 'Bupot_PPh15',
        TaxCategory.bupotPph26 => 'Bupot_PPh26',
        TaxCategory.lampiran => 'Lampiran',
      };

  static TaxCategory fromDb(String? value) {
    return TaxCategory.values.firstWhere(
      (c) => c.dbValue == value,
      orElse: () => TaxCategory.lampiran,
    );
  }
}

enum ZipCategoryGroup {
  all('all', 'Semua Dokumen'),
  spt('spt', 'SPT Saja'),
  bupot('bupot', 'Bupot Saja'),
  lampiran('lampiran', 'Lampiran Saja');

  final String value;
  final String label;

  const ZipCategoryGroup(this.value, this.label);
}

enum AuditAction {
  upload('upload', 'Upload'),
  download('download', 'Unduh File'),
  downloadZip('download_zip', 'Unduh ZIP'),
  delete('delete', 'Hapus'),
  updateMeta('update_meta', 'Ubah Metadata'),
  companyCreate('company_create', 'Tambah PT'),
  companyUpdate('company_update', 'Ubah PT');

  final String dbValue;
  final String label;

  const AuditAction(this.dbValue, this.label);

  static AuditAction fromDb(String? value) {
    return AuditAction.values.firstWhere(
      (a) => a.dbValue == value,
      orElse: () => AuditAction.upload,
    );
  }
}

class UserProfile {
  final String id;
  final String email;
  final String fullName;
  final AppRole role;
  final bool isActive;

  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.isActive = true,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      email: (json['email'] ?? '') as String,
      fullName: (json['full_name'] ?? '') as String,
      role: AppRole.fromDb(json['role'] as String?),
      isActive: (json['is_active'] ?? true) as bool,
    );
  }
}

class Company {
  final String id;
  final String npwp;
  final String name;
  final String picName;
  final String notes;
  final bool isActive;
  final DateTime createdAt;

  const Company({
    required this.id,
    required this.npwp,
    required this.name,
    this.picName = '',
    this.notes = '',
    this.isActive = true,
    required this.createdAt,
  });

  String get npwpDigits => npwp.replaceAll(RegExp(r'\D'), '');

  factory Company.fromJson(Map<String, dynamic> json) {
    return Company(
      id: json['id'] as String,
      npwp: (json['npwp'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      picName: (json['pic_name'] ?? '') as String,
      notes: (json['notes'] ?? '') as String,
      isActive: (json['is_active'] ?? true) as bool,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toWriteJson() => {
        'npwp': npwp.trim(),
        'name': name.trim(),
        'pic_name': picName.trim(),
        'notes': notes.trim(),
        'is_active': isActive,
      };
}

class TaxDocument {
  final String id;
  final String companyId;
  final String companyName;
  final String companyNpwp;
  final int taxYear;
  final int periodMonth;
  final TaxCategory category;
  final String taxType;
  final String documentNumber;
  final DateTime? issueDate;
  final double? dppAmount;
  final double? pphAmount;
  final int revisionNumber;
  final String? parentDocumentId;
  final bool isLatest;
  final String originalFileName;
  final String storedFileName;
  final String storagePath;
  final String mimeType;
  final String fileExtension;
  final int fileSizeBytes;
  final String notes;
  final String uploadedByEmail;
  final DateTime createdAt;

  const TaxDocument({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.companyNpwp,
    required this.taxYear,
    required this.periodMonth,
    required this.category,
    this.taxType = '',
    this.documentNumber = '',
    this.issueDate,
    this.dppAmount,
    this.pphAmount,
    this.revisionNumber = 0,
    this.parentDocumentId,
    this.isLatest = true,
    required this.originalFileName,
    required this.storedFileName,
    required this.storagePath,
    required this.mimeType,
    required this.fileExtension,
    required this.fileSizeBytes,
    this.notes = '',
    this.uploadedByEmail = '',
    required this.createdAt,
  });

  String get periodLabel =>
      '$taxYear-${periodMonth.toString().padLeft(2, '0')}';

  String get revisionLabel =>
      revisionNumber == 0 ? 'Normal' : 'Pembetulan ke-$revisionNumber';

  bool get isPdf => fileExtension.toLowerCase() == 'pdf';
  bool get isImage =>
      ['jpg', 'jpeg', 'png', 'webp'].contains(fileExtension.toLowerCase());

  factory TaxDocument.fromJson(Map<String, dynamic> json) {
    final compRaw = json['companies'];
    Map<String, dynamic>? comp;
    if (compRaw is Map<String, dynamic>) {
      comp = compRaw;
    }

    return TaxDocument(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      companyName: (comp?['name'] ?? json['company_name'] ?? '-') as String,
      companyNpwp: (comp?['npwp'] ?? json['company_npwp'] ?? '-') as String,
      taxYear: (json['tax_year'] as num).toInt(),
      periodMonth: (json['period_month'] as num).toInt(),
      category: TaxCategory.fromDb(json['category'] as String?),
      taxType: (json['tax_type'] ?? '') as String,
      documentNumber: (json['document_number'] ?? '') as String,
      issueDate: json['issue_date'] != null
          ? DateTime.tryParse(json['issue_date'] as String)
          : null,
      dppAmount: (json['dpp_amount'] as num?)?.toDouble(),
      pphAmount: (json['pph_amount'] as num?)?.toDouble(),
      revisionNumber: (json['revision_number'] as num?)?.toInt() ?? 0,
      parentDocumentId: json['parent_document_id'] as String?,
      isLatest: (json['is_latest'] ?? true) as bool,
      originalFileName: (json['original_file_name'] ?? '') as String,
      storedFileName: (json['stored_file_name'] ?? '') as String,
      storagePath: (json['storage_path'] ?? '') as String,
      mimeType: (json['mime_type'] ?? 'application/octet-stream') as String,
      fileExtension: (json['file_extension'] ?? '') as String,
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      notes: (json['notes'] ?? '') as String,
      uploadedByEmail: (json['uploaded_by_email'] ?? '') as String,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }
}

class AuditLogEntry {
  final String id;
  final String userEmail;
  final AuditAction action;
  final String? companyId;
  final String targetPath;
  final int fileCount;
  final Map<String, dynamic> details;
  final DateTime createdAt;

  const AuditLogEntry({
    required this.id,
    required this.userEmail,
    required this.action,
    this.companyId,
    this.targetPath = '',
    this.fileCount = 1,
    this.details = const {},
    required this.createdAt,
  });

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    return AuditLogEntry(
      id: json['id'] as String,
      userEmail: (json['user_email'] ?? '') as String,
      action: AuditAction.fromDb(json['action'] as String?),
      companyId: json['company_id'] as String?,
      targetPath: (json['target_path'] ?? '') as String,
      fileCount: (json['file_count'] as num?)?.toInt() ?? 1,
      details: (json['details'] as Map<String, dynamic>?) ?? const {},
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }
}

enum CompletenessStatus { lengkap, kurang, kosong }

class MonthCompleteness {
  final String companyId;
  final String companyName;
  final String npwp;
  final int month;
  final int totalFiles;
  final bool hasSpt;
  final bool hasBupot;
  final CompletenessStatus status;

  const MonthCompleteness({
    required this.companyId,
    required this.companyName,
    required this.npwp,
    required this.month,
    required this.totalFiles,
    required this.hasSpt,
    required this.hasBupot,
    required this.status,
  });
}

class ZipDownloadResult {
  final String? signedUrl;
  final String fileName;
  final int fileCount;
  final int zipSizeBytes;
  final int? expiresInSeconds;
  final bool downloadedLocally;

  const ZipDownloadResult({
    this.signedUrl,
    required this.fileName,
    required this.fileCount,
    required this.zipSizeBytes,
    this.expiresInSeconds,
    this.downloadedLocally = false,
  });
}

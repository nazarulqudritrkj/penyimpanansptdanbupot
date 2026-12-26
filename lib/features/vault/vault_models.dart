class VaultCompany {
  final String id;
  final String name;
  final DateTime createdAt;

  const VaultCompany({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  factory VaultCompany.fromJson(Map<String, dynamic> json) {
    return VaultCompany(
      id: json['id'] as String,
      name: (json['name'] ?? '') as String,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }
}

class VaultFolder {
  final String id;
  final String companyId;
  final String name;
  final DateTime createdAt;

  const VaultFolder({
    required this.id,
    required this.companyId,
    required this.name,
    required this.createdAt,
  });

  factory VaultFolder.fromJson(Map<String, dynamic> json) {
    return VaultFolder(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      name: (json['name'] ?? '') as String,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }
}

class VaultMonth {
  final int number;
  final String code;
  final String label;

  const VaultMonth(this.number, this.code, this.label);

  String get folderKey => '$code-$label';
  String get displayName => '$code - $label';
}

const List<VaultMonth> kVaultMonths = [
  VaultMonth(1, '01', 'Jan'),
  VaultMonth(2, '02', 'Feb'),
  VaultMonth(3, '03', 'Mar'),
  VaultMonth(4, '04', 'Apr'),
  VaultMonth(5, '05', 'Mei'),
  VaultMonth(6, '06', 'Jun'),
  VaultMonth(7, '07', 'Jul'),
  VaultMonth(8, '08', 'Agu'),
  VaultMonth(9, '09', 'Sep'),
  VaultMonth(10, '10', 'Okt'),
  VaultMonth(11, '11', 'Nov'),
  VaultMonth(12, '12', 'Des'),
];

class VaultFile {
  final String id;
  final String companyId;
  final String folderId;
  final String fileName;
  final String storagePath;
  final int fileSizeBytes;
  final String mimeType;
  final DateTime createdAt;

  const VaultFile({
    required this.id,
    required this.companyId,
    required this.folderId,
    required this.fileName,
    required this.storagePath,
    required this.fileSizeBytes,
    required this.mimeType,
    required this.createdAt,
  });

  /// Mengambil folder bulan dari segment `storage_path`:
  /// `{PT}/{Folder}/{01-Jan}/{ts}_{fileName}`.
  /// Jika file lama belum punya subfolder bulan, dikembalikan null.
  String? get monthKey {
    final parts = storagePath.split('/');
    if (parts.length >= 4) {
      final candidate = parts[2];
      for (final m in kVaultMonths) {
        if (m.folderKey == candidate) return m.folderKey;
      }
    }
    return null;
  }

  String get monthDisplayName {
    final key = monthKey;
    if (key == null) return 'Lainnya';
    for (final m in kVaultMonths) {
      if (m.folderKey == key) return m.displayName;
    }
    return key;
  }

  factory VaultFile.fromJson(Map<String, dynamic> json) {
    return VaultFile(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      folderId: json['folder_id'] as String,
      fileName: (json['file_name'] ?? '') as String,
      storagePath: (json['storage_path'] ?? '') as String,
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      mimeType: (json['mime_type'] ?? 'application/octet-stream') as String,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }
}

class VaultUtils {
  VaultUtils._();

  static String sanitizeSegment(String input) {
    final cleaned = input
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-')
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '');
    return cleaned.isEmpty ? 'item' : cleaned;
  }

  static String buildStoragePath({
    required String companyName,
    required String folderName,
    required VaultMonth month,
    required String fileName,
  }) {
    final pt = sanitizeSegment(companyName);
    final folder = sanitizeSegment(folderName);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final safeFile = sanitizeSegment(fileName);
    return '$pt/$folder/${month.folderKey}/${ts}_$safeFile';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String guessMimeType(String fileName) {
    final idx = fileName.lastIndexOf('.');
    final ext = idx > 0 ? fileName.substring(idx + 1).toLowerCase() : '';
    return switch (ext) {
      'pdf' => 'application/pdf',
      'zip' => 'application/zip',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'xls' => 'application/vnd.ms-excel',
      'csv' => 'text/csv',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
  }
}

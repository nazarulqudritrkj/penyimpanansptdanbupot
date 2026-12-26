import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../models/tax_models.dart';
import '../utils/tax_utils.dart';
import '../utils/web_download_helper.dart';

/// Service pemanggil Supabase Edge Function `create-tax-zip`
/// dengan opsi fallback kompresi client-side (package `archive`)
/// untuk folder kecil-menengah atau mode demo lokal.
class ZipDownloadService {
  final SupabaseClient? _client;

  ZipDownloadService({SupabaseClient? client}) : _client = client;

  /// Memanggil Edge Function `create-tax-zip` di Supabase untuk mengompres
  /// dokumen dari bucket privat `tax-vault` dan mengembalikan Signed Download URL.
  Future<ZipDownloadResult> requestServerZip({
    String? companyId,
    int? taxYear,
    int? periodMonth,
    ZipCategoryGroup categoryGroup = ZipCategoryGroup.all,
    List<String>? categories,
    List<String>? documentIds,
    bool onlyLatest = false,
    String? archiveName,
    bool autoTriggerBrowserDownload = true,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase client belum terhubung.');
    }

    final payload = <String, dynamic>{
      'company_id': ?companyId,
      'tax_year': ?taxYear,
      'period_month': ?periodMonth,
      'category_group': categoryGroup.value,
      if (categories != null && categories.isNotEmpty) 'categories': categories,
      if (documentIds != null && documentIds.isNotEmpty)
        'document_ids': documentIds,
      'only_latest': onlyLatest,
      if (archiveName != null && archiveName.trim().isNotEmpty)
        'archive_name': archiveName.trim(),
    };

    final response = await client.functions.invoke(
      AppConfig.zipFunctionName,
      body: payload,
    );

    if (response.status >= 400) {
      final errData = response.data;
      final msg = errData is Map<String, dynamic>
          ? (errData['error'] ?? 'Gagal membuat arsip ZIP').toString()
          : 'Gagal membuat arsip ZIP (HTTP ${response.status})';
      throw Exception(msg);
    }

    final data = response.data as Map<String, dynamic>;
    final signedUrl = data['signed_url'] as String?;
    final fileName = (data['file_name'] ?? 'Arsip_Pajak.zip') as String;
    final fileCount = (data['file_count'] as num?)?.toInt() ?? 0;
    final zipSizeBytes = (data['zip_size_bytes'] as num?)?.toInt() ?? 0;
    final expiresIn = (data['expires_in_seconds'] as num?)?.toInt();

    if (signedUrl == null || signedUrl.isEmpty) {
      throw Exception('Signed URL tidak dikembalikan oleh Edge Function.');
    }

    if (autoTriggerBrowserDownload) {
      WebDownloadHelper.downloadFromUrl(url: signedUrl, fileName: fileName);
    }

    return ZipDownloadResult(
      signedUrl: signedUrl,
      fileName: fileName,
      fileCount: fileCount,
      zipSizeBytes: zipSizeBytes,
      expiresInSeconds: expiresIn,
      downloadedLocally: false,
    );
  }

  /// Helper client-side ZIP untuk folder kecil-menengah (atau mode Demo Lokal).
  /// Menggunakan struktur folder: `{PT}_{NPWP}/{YYYY}/{MM}/{Kategori}/{NamaFile}`.
  Future<ZipDownloadResult> buildAndDownloadClientZip({
    required List<TaxDocument> documents,
    required Future<Uint8List> Function(TaxDocument doc) readFileBytes,
    required String archiveName,
  }) async {
    if (documents.isEmpty) {
      throw Exception('Tidak ada dokumen yang dipilih untuk diunduh.');
    }

    final archive = Archive();
    final usedPaths = <String>{};
    int added = 0;

    for (final doc in documents) {
      final bytes = await readFileBytes(doc);
      final ptFolder = TaxUtils.sanitizeFileSegment(
        '${doc.companyName}_${doc.companyNpwp.replaceAll(RegExp(r'\D'), '')}',
        maxLength: 50,
      );
      final mm = doc.periodMonth.toString().padLeft(2, '0');
      var entryPath =
          '$ptFolder/${doc.taxYear}/$mm/${doc.category.zipFolderName}/${doc.storedFileName}';

      if (usedPaths.contains(entryPath)) {
        final dot = entryPath.lastIndexOf('.');
        final suffix = '_${doc.id.substring(0, doc.id.length < 6 ? doc.id.length : 6)}';
        entryPath = dot > 0
            ? '${entryPath.substring(0, dot)}$suffix${entryPath.substring(dot)}'
            : '$entryPath$suffix';
      }
      usedPaths.add(entryPath);

      archive.addFile(ArchiveFile(entryPath, bytes.length, bytes));
      added++;
    }

    final encoded = ZipEncoder().encode(archive);
    final zipBytes = Uint8List.fromList(encoded);
    final fileName = archiveName.endsWith('.zip') ? archiveName : '$archiveName.zip';

    WebDownloadHelper.downloadBytes(
      bytes: zipBytes,
      fileName: fileName,
      mimeType: 'application/zip',
    );

    return ZipDownloadResult(
      fileName: fileName,
      fileCount: added,
      zipSizeBytes: zipBytes.length,
      downloadedLocally: true,
    );
  }

  /// Helper membangun manifest CSV saat file fisik tidak ada di mode demo.
  Uint8List buildDemoPlaceholderBytes(TaxDocument doc) {
    final text = StringBuffer()
      ..writeln('=== DOKUMEN DEMO TAXVAULT INDONESIA ===')
      ..writeln('Perusahaan : ${doc.companyName}')
      ..writeln('NPWP       : ${doc.companyNpwp}')
      ..writeln('Masa Pajak : ${doc.periodLabel}')
      ..writeln('Kategori   : ${doc.category.label}')
      ..writeln('No Dokumen : ${doc.documentNumber}')
      ..writeln('Revisi     : ${doc.revisionLabel}')
      ..writeln('Nama File  : ${doc.storedFileName}')
      ..writeln('Catatan    : ${doc.notes}');
    return Uint8List.fromList(utf8.encode(text.toString()));
  }
}

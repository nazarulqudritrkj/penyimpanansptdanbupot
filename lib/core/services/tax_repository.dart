import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../models/tax_models.dart';
import '../utils/tax_utils.dart';

class TaxRepository {
  final SupabaseClient? _client;

  TaxRepository({SupabaseClient? client}) : _client = client;

  bool get isLive => _client != null;

  Future<UserProfile?> fetchCurrentProfile() async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return null;

    final data = await client
        .from('user_profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (data == null) {
      return UserProfile(
        id: user.id,
        email: user.email ?? '',
        fullName: (user.email ?? 'User').split('@').first,
        role: AppRole.viewer,
      );
    }
    return UserProfile.fromJson(data);
  }

  Future<List<Company>> fetchCompanies() async {
    final client = _client!;
    final rows = await client
        .from('companies')
        .select()
        .order('name', ascending: true);
    return (rows as List)
        .map((e) => Company.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Company> upsertCompany({
    String? id,
    required String npwp,
    required String name,
    required String picName,
    required String notes,
    required bool isActive,
  }) async {
    final client = _client!;
    final payload = {
      'npwp': npwp.trim(),
      'name': name.trim(),
      'pic_name': picName.trim(),
      'notes': notes.trim(),
      'is_active': isActive,
    };

    if (id == null) {
      final row = await client
          .from('companies')
          .insert({
            ...payload,
            'created_by': client.auth.currentUser?.id,
          })
          .select()
          .single();
      await writeAuditLog(
        action: AuditAction.companyCreate,
        companyId: row['id'] as String,
        targetPath: name.trim(),
        details: {'npwp': npwp.trim()},
      );
      return Company.fromJson(row);
    } else {
      final row = await client
          .from('companies')
          .update(payload)
          .eq('id', id)
          .select()
          .single();
      await writeAuditLog(
        action: AuditAction.companyUpdate,
        companyId: id,
        targetPath: name.trim(),
        details: {'npwp': npwp.trim(), 'is_active': isActive},
      );
      return Company.fromJson(row);
    }
  }

  Future<List<TaxDocument>> fetchDocuments() async {
    final client = _client!;
    final rows = await client
        .from('tax_documents')
        .select('*, companies(name, npwp)')
        .eq('is_deleted', false)
        .order('created_at', ascending: false);

    return (rows as List)
        .map((e) => TaxDocument.fromJson(e as Map<String, dynamic>))
        .toList();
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
    final client = _client!;
    final ext = TaxUtils.extractExtension(originalFileName);
    final mime = TaxUtils.guessMimeType(ext);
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

    await client.storage.from(AppConfig.storageBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mime, upsert: false),
        );

    final user = client.auth.currentUser;
    final row = await client
        .from('tax_documents')
        .insert({
          'company_id': company.id,
          'tax_year': taxYear,
          'period_month': periodMonth,
          'category': category.dbValue,
          'tax_type': taxType.trim(),
          'document_number': documentNumber.trim(),
          'issue_date': issueDate?.toIso8601String().split('T').first,
          'dpp_amount': dppAmount,
          'pph_amount': pphAmount,
          'revision_number': revisionNumber,
          'parent_document_id': parentDocumentId,
          'is_latest': true,
          'original_file_name': originalFileName,
          'stored_file_name': storedName,
          'storage_path': storagePath,
          'mime_type': mime,
          'file_extension': ext,
          'file_size_bytes': bytes.length,
          'notes': notes.trim(),
          'uploaded_by': user?.id,
          'uploaded_by_email': user?.email ?? '',
        })
        .select('*, companies(name, npwp)')
        .single();

    final doc = TaxDocument.fromJson(row);
    await writeAuditLog(
      action: AuditAction.upload,
      companyId: company.id,
      documentId: doc.id,
      targetPath: storagePath,
      details: {
        'file_name': storedName,
        'category': category.dbValue,
        'revision_number': revisionNumber,
        'size_bytes': bytes.length,
      },
    );
    return doc;
  }

  Future<String> createSignedDownloadUrl(
    TaxDocument doc, {
    int expiresInSeconds = 600,
    bool forDownload = true,
  }) async {
    final client = _client!;
    final url = await client.storage
        .from(AppConfig.storageBucket)
        .createSignedUrl(
          doc.storagePath,
          expiresInSeconds,
          transform: null,
        );
    if (forDownload) {
      await writeAuditLog(
        action: AuditAction.download,
        companyId: doc.companyId,
        documentId: doc.id,
        targetPath: doc.storagePath,
        details: {'file_name': doc.storedFileName},
      );
    }
    return url;
  }

  Future<Uint8List> downloadFileBytes(TaxDocument doc) async {
    final client = _client!;
    return await client.storage
        .from(AppConfig.storageBucket)
        .download(doc.storagePath);
  }

  Future<void> softDeleteDocument(TaxDocument doc) async {
    final client = _client!;
    await client.from('tax_documents').update({
      'is_deleted': true,
      'deleted_at': DateTime.now().toIso8601String(),
      'deleted_by': client.auth.currentUser?.id,
    }).eq('id', doc.id);

    await writeAuditLog(
      action: AuditAction.delete,
      companyId: doc.companyId,
      documentId: doc.id,
      targetPath: doc.storagePath,
      details: {'file_name': doc.storedFileName},
    );
  }

  Future<List<AuditLogEntry>> fetchAuditLogs({int limit = 100}) async {
    final client = _client!;
    final rows = await client
        .from('audit_logs')
        .select()
        .order('created_at', ascending: false)
        .limit(limit);
    return (rows as List)
        .map((e) => AuditLogEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> writeAuditLog({
    required AuditAction action,
    String? companyId,
    String? documentId,
    String targetPath = '',
    int fileCount = 1,
    Map<String, dynamic> details = const {},
  }) async {
    final client = _client;
    if (client == null) return;
    final user = client.auth.currentUser;
    await client.from('audit_logs').insert({
      'user_id': user?.id,
      'user_email': user?.email ?? '',
      'action': action.dbValue,
      'company_id': companyId,
      'document_id': documentId,
      'target_path': targetPath,
      'file_count': fileCount,
      'details': details,
    });
  }
}

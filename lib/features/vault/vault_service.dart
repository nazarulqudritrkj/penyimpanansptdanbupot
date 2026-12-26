import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config/app_config.dart';
import 'vault_models.dart';

class VaultService {
  final SupabaseClient _client;

  VaultService(this._client);

  // --- PT ---
  Future<List<VaultCompany>> fetchCompanies() async {
    final rows = await _client
        .from('vault_companies')
        .select()
        .order('name', ascending: true);
    return (rows as List)
        .map((e) => VaultCompany.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<VaultCompany> createCompany(String name) async {
    final row = await _client
        .from('vault_companies')
        .insert({'name': name.trim()})
        .select()
        .single();
    return VaultCompany.fromJson(row);
  }

  Future<void> deleteCompany(VaultCompany company) async {
    // Hapus file fisik di storage terlebih dahulu
    final files = await _client
        .from('vault_files')
        .select('storage_path')
        .eq('company_id', company.id);
    final paths = (files as List)
        .map((e) => (e as Map<String, dynamic>)['storage_path'] as String)
        .toList();
    if (paths.isNotEmpty) {
      await _client.storage.from(AppConfig.storageBucket).remove(paths);
    }
    await _client.from('vault_companies').delete().eq('id', company.id);
  }

  // --- Folder ---
  Future<List<VaultFolder>> fetchFolders(String companyId) async {
    final rows = await _client
        .from('vault_folders')
        .select()
        .eq('company_id', companyId)
        .order('name', ascending: true);
    return (rows as List)
        .map((e) => VaultFolder.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<VaultFolder> createFolder({
    required String companyId,
    required String name,
  }) async {
    final row = await _client
        .from('vault_folders')
        .insert({'company_id': companyId, 'name': name.trim()})
        .select()
        .single();
    return VaultFolder.fromJson(row);
  }

  Future<void> deleteFolder(VaultFolder folder) async {
    final files = await _client
        .from('vault_files')
        .select('storage_path')
        .eq('folder_id', folder.id);
    final paths = (files as List)
        .map((e) => (e as Map<String, dynamic>)['storage_path'] as String)
        .toList();
    if (paths.isNotEmpty) {
      await _client.storage.from(AppConfig.storageBucket).remove(paths);
    }
    await _client.from('vault_folders').delete().eq('id', folder.id);
  }

  // --- File ---
  Future<List<VaultFile>> fetchFiles(String folderId) async {
    final rows = await _client
        .from('vault_files')
        .select()
        .eq('folder_id', folderId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => VaultFile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<VaultFile> uploadFile({
    required VaultCompany company,
    required VaultFolder folder,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (bytes.length > AppConfig.maxFileSizeBytes) {
      throw Exception('Ukuran file melebihi batas 50 MB.');
    }

    final mimeType = VaultUtils.guessMimeType(fileName);
    final storagePath = VaultUtils.buildStoragePath(
      companyName: company.name,
      folderName: folder.name,
      fileName: fileName,
    );

    await _client.storage.from(AppConfig.storageBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );

    final row = await _client
        .from('vault_files')
        .insert({
          'company_id': company.id,
          'folder_id': folder.id,
          'file_name': fileName,
          'storage_path': storagePath,
          'file_size_bytes': bytes.length,
          'mime_type': mimeType,
        })
        .select()
        .single();

    return VaultFile.fromJson(row);
  }

  Future<String> createDownloadUrl(VaultFile file) async {
    return await _client.storage
        .from(AppConfig.storageBucket)
        .createSignedUrl(file.storagePath, 600);
  }

  Future<void> deleteFile(VaultFile file) async {
    await _client.storage
        .from(AppConfig.storageBucket)
        .remove([file.storagePath]);
    await _client.from('vault_files').delete().eq('id', file.id);
  }
}

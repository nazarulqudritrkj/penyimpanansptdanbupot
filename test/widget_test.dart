import 'package:flutter_test/flutter_test.dart';
import 'package:penyimpanan/features/vault/vault_models.dart';

void main() {
  test('VaultUtils builds month-based storage path properly', () {
    final path = VaultUtils.buildStoragePath(
      companyName: 'PT. MITRA PETRO PROVITA',
      folderName: 'SPT 2026',
      month: kVaultMonths.first,
      fileName: 'laporan januari.pdf',
    );

    expect(path.startsWith('PT._MITRA_PETRO_PROVITA/SPT_2026/01-Jan/'), isTrue);
    expect(path.endsWith('_laporan_januari.pdf'), isTrue);
  });

  test('VaultFile parses month key from storage path', () {
    final file = VaultFile(
      id: '1',
      companyId: 'c1',
      folderId: 'f1',
      fileName: 'test.pdf',
      storagePath: 'PT_A/SPT_2026/12-Des/123_test.pdf',
      fileSizeBytes: 100,
      mimeType: 'application/pdf',
      createdAt: DateTime(2026, 12, 1),
    );

    expect(file.monthKey, '12-Des');
    expect(file.monthDisplayName, '12 - Des');
  });

  test('VaultUtils formats bytes cleanly', () {
    expect(VaultUtils.formatBytes(512), '512 B');
    expect(VaultUtils.formatBytes(2048), '2.0 KB');
  });
}

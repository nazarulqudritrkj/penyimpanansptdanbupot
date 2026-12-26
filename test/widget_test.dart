import 'package:flutter_test/flutter_test.dart';
import 'package:penyimpanan/features/vault/vault_models.dart';

void main() {
  test('VaultUtils sanitizes storage path properly', () {
    final path = VaultUtils.buildStoragePath(
      companyName: 'PT Maju Jaya',
      folderName: 'SPT 2026',
      fileName: 'laporan januari.pdf',
    );

    expect(path.startsWith('PT_Maju_Jaya/SPT_2026/'), isTrue);
    expect(path.endsWith('_laporan_januari.pdf'), isTrue);
  });

  test('VaultUtils formats bytes cleanly', () {
    expect(VaultUtils.formatBytes(512), '512 B');
    expect(VaultUtils.formatBytes(2048), '2.0 KB');
  });
}

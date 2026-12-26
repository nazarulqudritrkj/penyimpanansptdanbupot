import 'package:flutter_test/flutter_test.dart';
import 'package:penyimpanan/core/models/tax_models.dart';
import 'package:penyimpanan/core/utils/tax_utils.dart';

void main() {
  test('Standardized file naming matches specification', () {
    final company = Company(
      id: 'co-1',
      npwp: '01.234.567.8-012.000',
      name: 'PT Maju Jaya',
      createdAt: DateTime(2026, 1, 1),
    );

    final fileName = TaxUtils.buildStandardizedFileName(
      company: company,
      taxYear: 2026,
      periodMonth: 3,
      category: TaxCategory.bupotPph23,
      documentNumber: 'BP23-001',
      originalFileName: 'scan.pdf',
      revisionNumber: 0,
    );

    expect(
      fileName,
      '012345678012000_PT-Maju-Jaya_2026-03_BUPOT-PPh23_BP23-001.pdf',
    );
  });

  test('Auto-suggest parses year, month, and tax category from filename', () {
    final s = TaxUtils.suggestFromFileName('Bupot_PPh23_2026-04_Vendor.pdf');
    expect(s.year, 2026);
    expect(s.month, 4);
    expect(s.category, TaxCategory.bupotPph23);
  });
}

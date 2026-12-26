import 'package:intl/intl.dart';
import '../models/tax_models.dart';

class TaxUtils {
  TaxUtils._();

  static const List<String> monthNamesShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static const List<String> monthNamesFull = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static String monthLabel(int month) {
    final m = month.clamp(1, 12);
    return '${m.toString().padLeft(2, '0')} - ${monthNamesFull[m - 1]}';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String formatCurrency(double? amount) {
    if (amount == null) return '-';
    final f = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    return f.format(amount);
  }

  static String formatDate(DateTime? date) {
    if (date == null) return '-';
    return DateFormat('dd/MM/yyyy').format(date);
  }

  static String formatDateTime(DateTime date) {
    return DateFormat('dd/MM/yyyy HH:mm').format(date.toLocal());
  }

  static String sanitizeFileSegment(String input, {int maxLength = 40}) {
    final cleaned = input
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-')
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    if (cleaned.isEmpty) return 'DOC';
    return cleaned.length > maxLength ? cleaned.substring(0, maxLength) : cleaned;
  }

  /// Menghasilkan nama file standar:
  /// `[NPWP]_[PT]_[YYYY-MM]_[BUPOT-PPh23]_[NoDok].pdf`
  static String buildStandardizedFileName({
    required Company company,
    required int taxYear,
    required int periodMonth,
    required TaxCategory category,
    required String documentNumber,
    required String originalFileName,
    int revisionNumber = 0,
  }) {
    final ext = extractExtension(originalFileName);
    final npwp = company.npwpDigits.isEmpty ? 'NO-NPWP' : company.npwpDigits;
    final pt = sanitizeFileSegment(company.name, maxLength: 32);
    final period = '$taxYear-${periodMonth.toString().padLeft(2, '0')}';
    final docNo = documentNumber.trim().isNotEmpty
        ? sanitizeFileSegment(documentNumber, maxLength: 28)
        : sanitizeFileSegment(
            stripExtension(originalFileName),
            maxLength: 28,
          );
    final rev = revisionNumber > 0 ? '_REV$revisionNumber' : '';
    final suffix = ext.isNotEmpty ? '.$ext' : '';
    return '${npwp}_${pt}_${period}_${category.fileCode}_$docNo$rev$suffix';
  }

  /// Path terstruktur di bucket privat `tax-vault`:
  /// `{npwp_digits}/{YYYY}/{MM}/{category_db_value}/{standardized_file_name}`
  static String buildStoragePath({
    required Company company,
    required int taxYear,
    required int periodMonth,
    required TaxCategory category,
    required String storedFileName,
  }) {
    final npwp = company.npwpDigits.isEmpty ? 'unknown' : company.npwpDigits;
    final mm = periodMonth.toString().padLeft(2, '0');
    return '$npwp/$taxYear/$mm/${category.dbValue}/$storedFileName';
  }

  static String extractExtension(String fileName) {
    final idx = fileName.lastIndexOf('.');
    if (idx <= 0 || idx == fileName.length - 1) return '';
    return fileName.substring(idx + 1).toLowerCase();
  }

  static String stripExtension(String fileName) {
    final idx = fileName.lastIndexOf('.');
    if (idx <= 0) return fileName;
    return fileName.substring(0, idx);
  }

  static String guessMimeType(String ext) {
    return switch (ext.toLowerCase()) {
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

  /// Auto-suggest tahun & bulan pajak dari nama file (mis. `2026-03`, `202603`, `03_2026`).
  static ({int? year, int? month, TaxCategory? category}) suggestFromFileName(
    String fileName,
  ) {
    final lower = fileName.toLowerCase();
    int? year;
    int? month;

    final ymMatch = RegExp(r'(20\d{2})[-_\s/.](0?[1-9]|1[0-2])(?!\d)').firstMatch(lower);
    if (ymMatch != null) {
      year = int.tryParse(ymMatch.group(1)!);
      month = int.tryParse(ymMatch.group(2)!);
    } else {
      final compactMatch = RegExp(r'(20\d{2})(0[1-9]|1[0-2])(?!\d)').firstMatch(lower);
      if (compactMatch != null) {
        year = int.tryParse(compactMatch.group(1)!);
        month = int.tryParse(compactMatch.group(2)!);
      } else {
        final myMatch =
            RegExp(r'(?<!\d)(0?[1-9]|1[0-2])[-_\s/.](20\d{2})(?!\d)').firstMatch(lower);
        if (myMatch != null) {
          month = int.tryParse(myMatch.group(1)!);
          year = int.tryParse(myMatch.group(2)!);
        } else {
          final yearOnly = RegExp(r'(20\d{2})').firstMatch(lower);
          if (yearOnly != null) year = int.tryParse(yearOnly.group(1)!);
        }
      }
    }

    TaxCategory? category;
    if (lower.contains('pph23') || lower.contains('pph 23') || lower.contains('pph-23')) {
      category = TaxCategory.bupotPph23;
    } else if (lower.contains('pph21') || lower.contains('pph 21') || lower.contains('pph-21')) {
      category = TaxCategory.bupotPph21;
    } else if (lower.contains('4(2)') || lower.contains('4-2') || lower.contains('4_2') || lower.contains('pph4')) {
      category = TaxCategory.bupotPph4_2;
    } else if (lower.contains('pph15') || lower.contains('pph 15') || lower.contains('pph-15')) {
      category = TaxCategory.bupotPph15;
    } else if (lower.contains('pph26') || lower.contains('pph 26') || lower.contains('pph-26')) {
      category = TaxCategory.bupotPph26;
    } else if (lower.contains('tahunan')) {
      category = TaxCategory.sptTahunan;
    } else if (lower.contains('spt')) {
      category = TaxCategory.sptMasa;
    }

    return (year: year, month: month, category: category);
  }

  /// Export rekap metadata ke CSV (UTF-8 BOM agar terbuka rapi di Microsoft Excel).
  static String buildDocumentsCsv(List<TaxDocument> docs) {
    final buffer = StringBuffer('\uFEFF');
    buffer.writeln(
      'NPWP,Nama PT,Tahun Pajak,Masa Pajak,Kategori,Jenis Pajak,Nomor Dokumen,Tanggal Terbit,DPP,PPh,Status Revisi,Versi Terbaru,Nama File Standar,Nama File Asli,Ukuran (Byte),Diunggah Oleh,Waktu Upload,Catatan',
    );
    for (final d in docs) {
      final row = [
        d.companyNpwp,
        d.companyName,
        d.taxYear.toString(),
        d.periodMonth.toString().padLeft(2, '0'),
        d.category.label,
        d.taxType,
        d.documentNumber,
        d.issueDate != null ? formatDate(d.issueDate) : '',
        d.dppAmount?.toStringAsFixed(0) ?? '',
        d.pphAmount?.toStringAsFixed(0) ?? '',
        d.revisionLabel,
        d.isLatest ? 'Ya' : 'Tidak',
        d.storedFileName,
        d.originalFileName,
        d.fileSizeBytes.toString(),
        d.uploadedByEmail,
        formatDateTime(d.createdAt),
        d.notes,
      ].map(_csvEscape).join(',');
      buffer.writeln(row);
    }
    return buffer.toString();
  }

  static String _csvEscape(String value) {
    final escaped = value.replaceAll('"', '""');
    if (escaped.contains(',') || escaped.contains('"') || escaped.contains('\n')) {
      return '"$escaped"';
    }
    return escaped;
  }
}

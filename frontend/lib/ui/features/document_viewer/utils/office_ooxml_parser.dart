import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Parsed plain-paragraph representation of a `.docx` Word document.
class DocxDocumentContent {
  final List<String> paragraphs;

  const DocxDocumentContent({required this.paragraphs});
}

/// Parsed single worksheet from an `.xlsx` workbook.
class XlsxSheetData {
  final String name;
  final List<List<String>> rows;

  const XlsxSheetData({required this.name, required this.rows});
}

/// Parsed `.xlsx` workbook containing one or more worksheets.
class XlsxWorkbookContent {
  final List<XlsxSheetData> sheets;

  const XlsxWorkbookContent({required this.sheets});
}

/// Lightweight, zero-dependency OOXML parser for `.docx` and `.xlsx` using `package:archive`.
abstract final class OfficeOoxmlParser {
  static const int _maxCompressedBytes = 15 * 1024 * 1024;
  static const int _maxUncompressedBytes = 25 * 1024 * 1024;
  static const int _maxRowsPerSheet = 2000;
  static const int _maxColsPerRow = 60;

  /// Extracts readable paragraphs and formatted table rows from a `.docx` buffer.
  static DocxDocumentContent? parseDocx(Uint8List bytes) {
    final archive = _decodeZipSafely(bytes);
    if (archive == null) return null;
    final docEntry = archive.findFile('word/document.xml');
    if (docEntry == null) return null;

    final entryBytes = _readEntryBytes(docEntry);
    if (entryBytes == null) return null;
    final xml = utf8.decode(entryBytes, allowMalformed: true);
    final paragraphs = <String>[];

    final blockPattern = RegExp(
      r'<w:tbl\b[^>]*>.*?</w:tbl>|<w:p\b[^>]*>.*?</w:p>',
      dotAll: true,
    );
    for (final match in blockPattern.allMatches(xml)) {
      final block = match.group(0) ?? '';
      if (block.startsWith('<w:tbl')) {
        paragraphs.addAll(_parseDocxTable(block));
      } else {
        final line = _extractParagraphText(block);
        if (line.isNotEmpty) paragraphs.add(line);
      }
    }
    return DocxDocumentContent(paragraphs: paragraphs);
  }

  /// Extracts sheet names and 2D cell grids from an `.xlsx` byte buffer.
  static XlsxWorkbookContent? parseXlsx(Uint8List bytes) {
    final archive = _decodeZipSafely(bytes);
    if (archive == null) return null;

    final sharedStrings = _parseSharedStrings(archive);
    final sheetNames = _parseSheetNames(archive);
    final sheetFiles = archive.files
        .where(
          (f) =>
              f.isFile &&
              f.name.startsWith('xl/worksheets/sheet') &&
              f.name.endsWith('.xml'),
        )
        .toList()
      ..sort((a, b) => _sheetIndex(a.name).compareTo(_sheetIndex(b.name)));

    if (sheetFiles.isEmpty) return null;
    final sheets = <XlsxSheetData>[];
    for (var i = 0; i < sheetFiles.length; i++) {
      final entryBytes = _readEntryBytes(sheetFiles[i]);
      if (entryBytes == null) continue;
      final xml = utf8.decode(entryBytes, allowMalformed: true);
      final name = i < sheetNames.length ? sheetNames[i] : 'Sheet ${i + 1}';
      sheets.add(
        XlsxSheetData(name: name, rows: _parseWorksheetRows(xml, sharedStrings)),
      );
    }
    return sheets.isEmpty ? null : XlsxWorkbookContent(sheets: sheets);
  }

  static List<String> _parseDocxTable(String tblXml) {
    final tableLines = <String>[];
    for (final tr in RegExp(r'<w:tr\b[^>]*>(.*?)</w:tr>', dotAll: true)
        .allMatches(tblXml)) {
      final rowCells = <String>[];
      final trXml = tr.group(1) ?? '';
      for (final tc in RegExp(r'<w:tc\b[^>]*>(.*?)</w:tc>', dotAll: true)
          .allMatches(trXml)) {
        final tcXml = tc.group(1) ?? '';
        final cellParts = <String>[];
        for (final p in RegExp(r'<w:p\b[^>]*>.*?</w:p>', dotAll: true)
            .allMatches(tcXml)) {
          final text = _extractParagraphText(p.group(0) ?? '');
          if (text.isNotEmpty) cellParts.add(text);
        }
        rowCells.add(cellParts.join(' '));
      }
      final joined = rowCells.join('  |  ').trim();
      if (joined.isNotEmpty) tableLines.add(joined);
    }
    return tableLines;
  }

  static String _extractParagraphText(String pXml) {
    final buffer = StringBuffer();
    final tokenMatches = RegExp(
      r'<w:t\b[^>]*>(.*?)</w:t>|<w:tab\b[^>]*/?>|<w:br\b[^>]*/?>',
      dotAll: true,
    ).allMatches(pXml);
    for (final token in tokenMatches) {
      final raw = token.group(0) ?? '';
      if (raw.startsWith('<w:tab')) {
        buffer.write('    ');
      } else if (raw.startsWith('<w:br')) {
        buffer.write('\n');
      } else {
        buffer.write(_decodeXmlEntities(token.group(1) ?? ''));
      }
    }
    return buffer.toString().trim();
  }

  static Archive? _decodeZipSafely(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > _maxCompressedBytes) return null;
    try {
      final input = InputMemoryStream(bytes);
      final directory = ZipDirectory()..read(input);
      var declaredTotal = 0;
      for (final header in directory.fileHeaders) {
        final size = header.uncompressedSize;
        if (size < 0 || size > _maxUncompressedBytes) return null;
        declaredTotal += size;
        if (declaredTotal > _maxUncompressedBytes) return null;
      }
      return ZipDecoder().decodeBytes(bytes);
    } on Object {
      return null;
    }
  }

  static List<int>? _readEntryBytes(ArchiveFile file) {
    if (file.size < 0 || file.size > _maxUncompressedBytes) return null;
    final content = file.content;
    if (content.length <= _maxUncompressedBytes) {
      return content;
    }
    return null;
  }

  static List<String> _parseSharedStrings(Archive archive) {
    final entry = archive.findFile('xl/sharedStrings.xml');
    if (entry == null) return const [];
    final entryBytes = _readEntryBytes(entry);
    if (entryBytes == null) return const [];
    final xml = utf8.decode(entryBytes, allowMalformed: true);
    final result = <String>[];
    for (final si in RegExp(r'<si\b[^>]*>(.*?)</si>', dotAll: true)
        .allMatches(xml)) {
      final inner = si.group(1) ?? '';
      final sb = StringBuffer();
      for (final t in RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true)
          .allMatches(inner)) {
        sb.write(_decodeXmlEntities(t.group(1) ?? ''));
      }
      result.add(sb.toString());
    }
    return result;
  }

  static List<String> _parseSheetNames(Archive archive) {
    final entry = archive.findFile('xl/workbook.xml');
    if (entry == null) return const [];
    final entryBytes = _readEntryBytes(entry);
    if (entryBytes == null) return const [];
    final xml = utf8.decode(entryBytes, allowMalformed: true);
    final names = <String>[];
    for (final m in RegExp(r'<sheet\b[^>]*\bname="([^"]*)"').allMatches(xml)) {
      names.add(_decodeXmlEntities(m.group(1) ?? 'Sheet'));
    }
    return names;
  }

  static List<List<String>> _parseWorksheetRows(
    String xml,
    List<String> sharedStrings,
  ) {
    final rows = <List<String>>[];
    for (final rowMatch in RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true)
        .allMatches(xml)) {
      if (rows.length >= _maxRowsPerSheet) break;
      final rowXml = rowMatch.group(1) ?? '';
      final cells = <int, String>{};
      var maxCol = -1;
      for (final cellMatch in RegExp(
        r'<c\b([^>]*)>(.*?)</c>',
        dotAll: true,
      ).allMatches(rowXml)) {
        final attrs = cellMatch.group(1) ?? '';
        final body = cellMatch.group(2) ?? '';
        final ref = RegExp(r'\br="([A-Z]+)\d+"').firstMatch(attrs)?.group(1);
        final colIndex = ref != null ? _columnRefToIndex(ref) : maxCol + 1;
        if (colIndex >= _maxColsPerRow) continue;
        if (colIndex > maxCol) maxCol = colIndex;
        cells[colIndex] = _extractCellValue(attrs, body, sharedStrings);
      }
      if (maxCol < 0) continue;
      rows.add(List.generate(maxCol + 1, (idx) => cells[idx] ?? ''));
    }
    return rows;
  }

  static String _extractCellValue(
    String attrs,
    String body,
    List<String> sharedStrings,
  ) {
    final type = RegExp(r'\bt="([^"]*)"').firstMatch(attrs)?.group(1);
    if (type == 'inlineStr') {
      final sb = StringBuffer();
      for (final m in RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true)
          .allMatches(body)) {
        sb.write(_decodeXmlEntities(m.group(1) ?? ''));
      }
      return sb.toString();
    }
    final v =
        RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1) ?? '';
    if (type == 's') {
      final idx = int.tryParse(v);
      if (idx != null && idx >= 0 && idx < sharedStrings.length) {
        return sharedStrings[idx];
      }
    } else if (type == 'b') {
      return v == '1' ? 'TRUE' : 'FALSE';
    }
    return _decodeXmlEntities(v);
  }

  static int _columnRefToIndex(String letters) {
    var index = 0;
    for (var i = 0; i < letters.length; i++) {
      index = index * 26 + (letters.codeUnitAt(i) - 64);
    }
    return index - 1;
  }

  static int _sheetIndex(String name) {
    final m = RegExp(r'sheet(\d+)\.xml$').firstMatch(name);
    return int.tryParse(m?.group(1) ?? '') ?? 0;
  }

  static String _decodeXmlEntities(String input) {
    if (!input.contains('&')) return input;
    return input
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&amp;', '&');
  }
}

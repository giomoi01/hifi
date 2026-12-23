import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/media_repository.dart';
import '../../../../data/services/native_media_service.dart';
import '../../../../domain/models/vault_item.dart';
import '../utils/office_ooxml_parser.dart';

/// ViewModel managing encrypted document decryption, TXT/PDF/DOCX/XLSX previews, unhide, and export.
class DocumentViewerViewModel extends ChangeNotifier {
  static const int _maxTextPreviewBytes = 2 * 1024 * 1024; // 2MB
  static const int _maxOfficePreviewBytes = 15 * 1024 * 1024; // 15MB

  VaultItem _item;
  final MediaRepository _mediaRepository;
  final AuthRepository _authRepository;
  final NativeMediaPort? _nativeMediaService;
  final List<String> _tempFilePaths = [];

  Uint8List? _plainBytes;
  String? _textPreview;
  DocxDocumentContent? _docxContent;
  XlsxWorkbookContent? _xlsxContent;
  int _selectedSheetIndex = 0;

  String? _pdfTempPath;
  int _pdfPageCount = 0;
  int _pdfCurrentPage = 0;
  Uint8List? _pdfPageBytes;
  bool _isPdfPageLoading = false;

  String _searchQuery = '';
  bool _isEditingText = false;
  bool _isSavingText = false;

  bool _isLoading = false;
  String? _errorMessage;

  DocumentViewerViewModel({
    required VaultItem item,
    required this._mediaRepository,
    required this._authRepository,
    this._nativeMediaService,
  }) : _item = item; // ignore: prefer_initializing_formals

  VaultItem get item => _item;
  DocxDocumentContent? get docxContent => _docxContent;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _isLoading;
  bool get isPdfPageLoading => _isPdfPageLoading;
  bool get isPdf =>
      p.extension(item.originalName).toLowerCase() == '.pdf' ||
      item.mimeType.toLowerCase() == 'application/pdf';
  bool get isEditableText =>
      _textPreview != null && !isPdf && _docxContent == null && _xlsxContent == null;
  bool get isEditingText => _isEditingText;
  bool get isSavingText => _isSavingText;
  String get searchQuery => _searchQuery;
  int get pdfCurrentPage => _pdfCurrentPage;
  Uint8List? get pdfPageBytes => _pdfPageBytes;
  int get pdfPageCount => _pdfPageCount;
  Uint8List? get plainBytes => _plainBytes;
  int get selectedSheetIndex => _selectedSheetIndex;
  String? get textPreview => _textPreview;
  XlsxWorkbookContent? get xlsxContent => _xlsxContent;

  /// Permanently deletes [item] from the vault, returning `true` on success.
  Future<bool> deleteItem() async {
    _setLoading(true);
    try {
      await _mediaRepository.deleteItems([item.id]);
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xóa tài liệu: $e';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  @override
  void dispose() {
    _cleanupTempFiles();
    super.dispose();
  }

  /// Decrypts and exports [item] into [dir], returning `true` on success.
  Future<bool> exportTo(String dir) async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return false;

    _setLoading(true);
    try {
      final destPath = await _resolveUniqueDestPath(dir, item.originalName);
      await _mediaRepository.exportItemToPath(
        item: item,
        destPath: destPath,
        masterKey: masterKey,
      );
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xuất tài liệu: $e';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Decrypts [item] and initializes the appropriate TXT, PDF, DOCX, or XLSX preview.
  Future<void> load() async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return;

    final ext = p.extension(item.originalName).toLowerCase();
    if (isPdf && _nativeMediaService != null) {
      await _loadPdf(masterKey);
      return;
    }

    if ((ext == '.docx' || ext == '.xlsx') &&
        item.sizeBytes <= _maxOfficePreviewBytes) {
      await _loadOfficeOoxml(ext, masterKey);
      return;
    }

    if (item.usesCtrStream || item.sizeBytes > _maxTextPreviewBytes) {
      _plainBytes = null;
      _textPreview = null;
      return;
    }

    _setLoading(true);
    try {
      final bytes = await _mediaRepository.decryptItemBytes(
        item: item,
        masterKey: masterKey,
      );
      _plainBytes = bytes;
      _textPreview = _tryDecodeUtf8Text(bytes);
    } catch (e) {
      _errorMessage = 'Không thể giải mã tài liệu: $e';
    } finally {
      _setLoading(false);
    }
  }

  /// Switches to [pageIndex] in a loaded PDF document without wiping the screen.
  Future<void> loadPdfPage(int pageIndex) async {
    final path = _pdfTempPath;
    final native = _nativeMediaService;
    if (path == null || native == null) return;
    if (pageIndex < 0 || pageIndex >= _pdfPageCount) return;

    _isPdfPageLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _pdfCurrentPage = pageIndex;
      _pdfPageBytes = await native.renderPdfPage(path, pageIndex: pageIndex);
    } catch (e) {
      _errorMessage = 'Không thể hiển thị trang PDF: $e';
    } finally {
      _isPdfPageLoading = false;
      notifyListeners();
    }
  }

  /// Updates the search query used for highlighting matches in TXT preview.
  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  /// Toggles inline text editing mode for UTF-8 text documents.
  void setEditingText(bool editing) {
    if (!isEditableText && editing) return;
    _isEditingText = editing;
    _errorMessage = null;
    notifyListeners();
  }

  /// Re-encrypts and persists edited UTF-8 [newContent] into the vault.
  Future<bool> saveTextContent(String newContent) async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return false;

    _isSavingText = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final bytes = Uint8List.fromList(utf8.encode(newContent));
      final updated = await _mediaRepository.updateDocumentTextBytes(
        item: _item,
        plainBytes: bytes,
        masterKey: masterKey,
      );
      _item = updated;
      _plainBytes = bytes;
      _textPreview = newContent;
      _isEditingText = false;
      return true;
    } catch (e) {
      _errorMessage = 'Không thể lưu tài liệu: $e';
      return false;
    } finally {
      _isSavingText = false;
      notifyListeners();
    }
  }

  /// Selects an Excel worksheet tab by [index].
  void selectXlsxSheet(int index) {
    final sheets = _xlsxContent?.sheets;
    if (sheets == null || index < 0 || index >= sheets.length) return;
    _selectedSheetIndex = index;
    notifyListeners();
  }

  /// Registers a temporary file path to be deleted when this ViewModel disposes.
  void trackTempFile(String path) {
    if (!_tempFilePaths.contains(path)) {
      _tempFilePaths.add(path);
    }
  }

  /// Restores [item] to its original folder (or [customDir]) and removes it from the vault.
  Future<UnhideBatchResult?> unhideItem({String? customDir}) async {
    final masterKey = _requireMasterKey();
    if (masterKey == null) return null;

    _setLoading(true);
    try {
      return await _mediaRepository.unhideItems(
        items: [item],
        masterKey: masterKey,
        customDir: customDir,
      );
    } catch (e) {
      _errorMessage = 'Không thể bỏ ẩn tài liệu: $e';
      return null;
    } finally {
      _setLoading(false);
    }
  }

  void _cleanupTempFiles() {
    for (final path in _tempFilePaths) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      } catch (_) {}
    }
    _tempFilePaths.clear();
  }

  Future<void> _loadOfficeOoxml(String ext, Uint8List masterKey) async {
    _setLoading(true);
    try {
      final bytes = await _mediaRepository.decryptItemBytes(
        item: item,
        masterKey: masterKey,
      );
      _plainBytes = bytes;
      if (ext == '.docx') {
        _docxContent = await Isolate.run(
          () => OfficeOoxmlParser.parseDocx(bytes),
        );
      } else {
        _xlsxContent = await Isolate.run(
          () => OfficeOoxmlParser.parseXlsx(bytes),
        );
        _selectedSheetIndex = 0;
      }
    } catch (e) {
      _errorMessage = 'Không thể đọc tài liệu Office: $e';
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _loadPdf(Uint8List masterKey) async {
    _setLoading(true);
    try {
      final tempDir = await getTemporaryDirectory();
      final tempPdfPath = p.join(
        tempDir.path,
        'unhide_pdf_${item.id}_${DateTime.now().microsecondsSinceEpoch}.pdf',
      );
      trackTempFile(tempPdfPath);
      await _mediaRepository.exportItemToPath(
        item: item,
        destPath: tempPdfPath,
        masterKey: masterKey,
      );
      _pdfTempPath = tempPdfPath;
      _pdfPageCount = await _nativeMediaService!.renderPdfPageCount(
        tempPdfPath,
      );
      if (_pdfPageCount > 0) {
        _pdfCurrentPage = 0;
        _pdfPageBytes = await _nativeMediaService.renderPdfPage(
          tempPdfPath,
          pageIndex: 0,
        );
      }
    } catch (e) {
      _errorMessage = 'Không thể mở PDF: $e';
    } finally {
      _setLoading(false);
    }
  }

  Uint8List? _requireMasterKey() {
    final key = _authRepository.activeMasterKey;
    if (key == null) {
      _errorMessage = 'Kho lưu trữ đang bị khóa.';
      notifyListeners();
    }
    return key;
  }

  Future<String> _resolveUniqueDestPath(String dir, String fileName) async {
    var candidate = p.join(dir, fileName);
    if (!await File(candidate).exists()) return candidate;

    final baseName = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var counter = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(dir, '${baseName}_$counter$ext');
      counter++;
    }
    return candidate;
  }

  void _setLoading(bool value) {
    _isLoading = value;
    if (value) _errorMessage = null;
    notifyListeners();
  }

  String? _tryDecodeUtf8Text(Uint8List bytes) {
    if (bytes.length > _maxTextPreviewBytes) return null;
    if (bytes.contains(0)) return null;
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      return null;
    }
  }
}

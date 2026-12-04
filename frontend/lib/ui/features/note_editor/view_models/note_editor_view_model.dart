import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/repositories/note_repository.dart';
import '../../../../domain/models/vault_note.dart';

/// ViewModel managing creation, editing, saving, and deletion of a [VaultNote].
class NoteEditorViewModel extends ChangeNotifier {
  final String folderId;
  final NoteRepository _noteRepository;
  final Uuid _uuid;

  VaultNote? _initialNote;
  String _title;
  String _content;
  bool _isSaving = false;
  String? _errorMessage;

  NoteEditorViewModel({
    required this.folderId,
    VaultNote? initialNote,
    required this._noteRepository,
    Uuid? uuid,
  })  : _initialNote = initialNote,
        _uuid = uuid ?? const Uuid(),
        _title = initialNote?.title ?? '',
        _content = initialNote?.content ?? '';

  /// Current note title draft.
  String get title => _title;

  /// Current note body content draft.
  String get content => _content;

  /// Whether a save or delete operation is currently running.
  bool get isSaving => _isSaving;

  /// Latest user-facing error message, or `null` if none.
  String? get errorMessage => _errorMessage;

  /// Whether this editor is creating a brand-new note rather than editing one.
  bool get isNewNote => _initialNote == null;

  /// Updates the note [title] draft.
  void setTitle(String value) {
    _title = value;
    _errorMessage = null;
    notifyListeners();
  }

  /// Updates the note [content] draft.
  void setContent(String value) {
    _content = value;
    _errorMessage = null;
    notifyListeners();
  }

  /// Validates and persists the note in SQLCipher, returning `true` on success.
  Future<bool> save() async {
    final trimmedTitle = _title.trim();
    if (trimmedTitle.isEmpty && _content.trim().isEmpty) {
      _errorMessage = 'Vui lòng nhập tiêu đề hoặc nội dung ghi chú.';
      notifyListeners();
      return false;
    }

    _setSaving(true);
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final existing = _initialNote;
      final note = VaultNote(
        id: existing?.id ?? _uuid.v4(),
        folderId: existing?.folderId ?? folderId,
        title: trimmedTitle.isEmpty ? 'Ghi chú không tiêu đề' : trimmedTitle,
        content: _content,
        updatedAt: now,
        createdAt: existing?.createdAt ?? now,
      );
      await _noteRepository.saveNote(note);
      _initialNote = note;
      _title = note.title;
      return true;
    } catch (e) {
      _errorMessage = 'Không thể lưu ghi chú: $e';
      return false;
    } finally {
      _setSaving(false);
    }
  }

  /// Deletes the existing note from SQLCipher, returning `true` on success.
  Future<bool> delete() async {
    final existing = _initialNote;
    if (existing == null) return false;

    _setSaving(true);
    try {
      await _noteRepository.deleteNote(existing.id);
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xóa ghi chú: $e';
      return false;
    } finally {
      _setSaving(false);
    }
  }

  void _setSaving(bool value) {
    _isSaving = value;
    if (value) _errorMessage = null;
    notifyListeners();
  }
}

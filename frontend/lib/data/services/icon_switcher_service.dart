import 'package:flutter/services.dart';

/// Descriptor for a supported disguise app launcher icon option.
class AppIconOption {
  final String id;
  final String label;

  const AppIconOption({
    required this.id,
    required this.label,
  });

  static const String calculatorId = 'calculator';
  static const String notesId = 'notes';

  /// Available launcher icon options exposed in Settings.
  static const List<AppIconOption> values = [
    AppIconOption(
      id: calculatorId,
      label: 'Máy tính (Mặc định)',
    ),
    AppIconOption(
      id: notesId,
      label: 'Ghi chú (Ngụy trang phụ)',
    ),
  ];
}

/// Port for switching and querying the active native launcher icon.
abstract class IconSwitcherPort {
  /// Switches the native launcher icon to [iconId]. Returns `true` on success.
  Future<bool> switchIcon(String iconId);

  /// Returns the currently active native launcher icon identifier.
  Future<String> getCurrentIcon();
}

/// [IconSwitcherPort] backed by the `com.vn.hifi/icon` platform channel.
class MethodChannelIconSwitcher implements IconSwitcherPort {
  static const MethodChannel _defaultChannel =
      MethodChannel('com.vn.hifi/icon');

  final MethodChannel _channel;

  const MethodChannelIconSwitcher([MethodChannel? channel])
      : _channel = channel ?? _defaultChannel;

  @override
  Future<bool> switchIcon(String iconId) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setAppIcon',
        <String, dynamic>{'iconId': iconId},
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<String> getCurrentIcon() async {
    try {
      final result = await _channel.invokeMethod<String>('getAppIcon');
      if (result == AppIconOption.notesId) {
        return AppIconOption.notesId;
      }
      return AppIconOption.calculatorId;
    } on PlatformException {
      return AppIconOption.calculatorId;
    } on MissingPluginException {
      return AppIconOption.calculatorId;
    }
  }
}

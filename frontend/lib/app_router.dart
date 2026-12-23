import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'app_dependencies.dart';
import 'data/services/icon_switcher_service.dart';
import 'domain/models/vault_folder.dart';
import 'domain/models/vault_item.dart';
import 'domain/models/vault_note.dart';
import 'ui/features/calculator/view_models/calculator_view_model.dart';
import 'ui/features/calculator/views/calculator_screen.dart';
import 'ui/features/document_viewer/view_models/document_viewer_view_model.dart';
import 'ui/features/document_viewer/views/document_viewer_screen.dart';
import 'ui/features/folder_detail/view_models/folder_detail_view_model.dart';
import 'ui/features/folder_detail/views/folder_detail_screen.dart';
import 'ui/features/intruder_logs/view_models/intruder_logs_view_model.dart';
import 'ui/features/intruder_logs/views/intruder_logs_screen.dart';
import 'ui/features/media_viewer/view_models/media_viewer_view_model.dart';
import 'ui/features/media_viewer/views/media_viewer_screen.dart';
import 'ui/features/note_editor/view_models/note_editor_view_model.dart';
import 'ui/features/note_editor/views/note_editor_screen.dart';
import 'ui/features/pin_config/view_models/pin_config_view_model.dart';
import 'ui/features/pin_config/views/pin_config_screen.dart';
import 'ui/features/settings/view_models/settings_view_model.dart';
import 'ui/features/settings/views/settings_screen.dart';
import 'ui/features/splash/views/splash_screen.dart';
import 'ui/features/vault_folders/view_models/vault_folders_view_model.dart';
import 'ui/features/vault_folders/views/vault_folders_screen.dart';
import 'ui/features/video_player/view_models/video_player_view_model.dart';
import 'ui/features/video_player/views/video_player_screen.dart';

/// Application route paths.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String calculator = '/';
  static const String pinConfig = '/pin-config';
  static const String vault = '/vault';
  static const String folderDetail = '/vault/folder/:id';
  static const String mediaViewer = '/viewer/image';
  static const String videoPlayer = '/viewer/video';
  static const String documentViewer = '/viewer/doc';
  static const String noteEditor = '/viewer/note';
  static const String settings = '/settings';
  static const String intruderLogs = '/settings/intruders';

  /// Builds a concrete folder detail route path for [id].
  static String folderDetailPath(String id) => '/vault/folder/$id';
}

/// Builds a [GoRouter] configured with [initialLocation].
GoRouter createAppRouter({
  String initialLocation = AppRoutes.calculator,
  String nextRouteAfterSplash = AppRoutes.calculator,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: _buildAppRoutes(nextRouteAfterSplash),
  );
}

List<RouteBase> _buildAppRoutes(String nextRouteAfterSplash) {
  return [
    GoRoute(
      path: AppRoutes.splash,
      builder: (context, state) => SplashScreen(
        onFinished: () => context.go(nextRouteAfterSplash),
      ),
    ),
    GoRoute(path: AppRoutes.calculator, builder: _buildCalculatorRoute),
    GoRoute(path: AppRoutes.pinConfig, builder: _buildPinConfigRoute),
    GoRoute(path: AppRoutes.vault, builder: _buildVaultRoute),
    GoRoute(path: AppRoutes.folderDetail, builder: _buildFolderDetailRoute),
    GoRoute(path: AppRoutes.mediaViewer, builder: _buildMediaViewerRoute),
    GoRoute(path: AppRoutes.videoPlayer, builder: _buildVideoPlayerRoute),
    GoRoute(path: AppRoutes.documentViewer, builder: _buildDocumentViewerRoute),
    GoRoute(path: AppRoutes.noteEditor, builder: _buildNoteEditorRoute),
    GoRoute(path: AppRoutes.settings, builder: _buildSettingsRoute),
    GoRoute(path: AppRoutes.intruderLogs, builder: _buildIntruderLogsRoute),
  ];
}

Widget _buildCalculatorRoute(BuildContext context, GoRouterState state) {
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<CalculatorViewModel>(
    create: (_) => CalculatorViewModel(
      authRepository: deps.authRepository,
      databaseService: deps.databaseService,
      storageService: deps.storageService,
      settingsRepository: deps.settingsRepository,
      intruderCamera: deps.intruderCamera,
      intruderRepository: deps.intruderRepository,
      secureStorage: deps.secureStorage,
      appUpdateService: deps.appUpdateService,
    ),
    child: Builder(
      builder: (context) => CalculatorScreen(
        viewModel: context.read<CalculatorViewModel>(),
        onUnlocked: () => context.go(AppRoutes.vault),
        onRecoverPinTap: () =>
            context.go('${AppRoutes.pinConfig}?mode=recover'),
      ),
    ),
  );
}

Widget _buildPinConfigRoute(BuildContext context, GoRouterState state) {
  final mode = _parsePinConfigMode(state.uri.queryParameters['mode']);
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<PinConfigViewModel>(
    create: (_) => PinConfigViewModel(
      authRepository: deps.authRepository,
      databaseService: deps.databaseService,
      mode: mode,
    ),
    child: Builder(
      builder: (context) => PinConfigScreen(
        viewModel: context.read<PinConfigViewModel>(),
        onDisguiseAsCalculator: mode == PinConfigMode.initial
            ? () => _enableCalculatorDisguise(deps)
            : null,
        onCompleted: () async {
          if (context.canPop()) {
            context.pop(true);
            return;
          }
          await deps.lockVault();
          if (context.mounted) {
            context.go(AppRoutes.calculator);
          }
        },
      ),
    ),
  );
}

Future<bool> _enableCalculatorDisguise(AppDependencies deps) async {
  final switched = await deps.iconSwitcher.switchIcon(
    AppIconOption.calculatorId,
  );
  if (!switched) return false;
  final current = await deps.settingsRepository.loadSettings();
  await deps.settingsRepository.saveSettings(
    current.copyWith(appIcon: AppIconOption.calculatorId),
  );
  return true;
}

Future<void> _lockAndGoCalculator(BuildContext context, AppDependencies deps) async {
  await deps.lockVault();
  if (context.mounted) {
    context.go(AppRoutes.calculator);
  }
}

Widget _buildVaultRoute(BuildContext context, GoRouterState state) {
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<VaultFoldersViewModel>(
    create: (_) {
      final viewModel = VaultFoldersViewModel(
        folderRepository: deps.folderRepository,
        mediaRepository: deps.mediaRepository,
        noteRepository: deps.noteRepository,
        authRepository: deps.authRepository,
        appUpdateService: deps.appUpdateService,
      )..loadFolders();
      unawaited(viewModel.loadPendingSharedFiles(deps.nativeMediaService));
      if (!deps.hasCheckedUpdateThisSession &&
          !deps.authRepository.isDecoyMode) {
        deps.hasCheckedUpdateThisSession = true;
        unawaited(viewModel.checkForUpdateInBackground());
      }
      return viewModel;
    },
    child: Builder(
      builder: (context) => VaultFoldersScreen(
        viewModel: context.read<VaultFoldersViewModel>(),
        onFolderTap: (folder) async {
          final viewModel = context.read<VaultFoldersViewModel>();
          await context.push(
            AppRoutes.folderDetailPath(folder.id),
            extra: folder,
          );
          if (context.mounted) {
            await viewModel.loadFolders();
          }
        },
        onLockTap: () => _lockAndGoCalculator(context, deps),
        onSettingsTap: () async {
          final viewModel = context.read<VaultFoldersViewModel>();
          await context.push(AppRoutes.settings);
          if (context.mounted) {
            await viewModel.loadFolders();
          }
        },
      ),
    ),
  );
}

Widget _buildFolderDetailRoute(BuildContext context, GoRouterState state) {
  final extra = state.extra;
  if (extra is VaultFolder) {
    return _provideFolderDetailScreen(context, extra);
  }
  final folderId = state.pathParameters['id'] ?? '';
  return _FolderDetailResolver(folderId: folderId);
}

Widget _provideFolderDetailScreen(BuildContext context, VaultFolder folder) {
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<FolderDetailViewModel>(
    create: (_) => FolderDetailViewModel(
      folder: folder,
      folderRepository: deps.folderRepository,
      mediaRepository: deps.mediaRepository,
      noteRepository: deps.noteRepository,
      authRepository: deps.authRepository,
    )..loadContent(),
    child: Builder(
      builder: (context) => FolderDetailScreen(
        viewModel: context.read<FolderDetailViewModel>(),
        onItemTap: (item) async {
          await context.push(_viewerRouteForItem(item.type), extra: item);
          if (context.mounted) {
            await context.read<FolderDetailViewModel>().loadContent();
          }
        },
        onNoteTap: (note) async {
          await context.push(
            AppRoutes.noteEditor,
            extra: <String, dynamic>{'folderId': folder.id, 'note': note},
          );
          if (context.mounted) {
            await context.read<FolderDetailViewModel>().loadContent();
          }
        },
        onCreateNoteTap: () async {
          final viewModel = context.read<FolderDetailViewModel>();
          await context.push(
            '${AppRoutes.noteEditor}?folderId=${Uri.encodeComponent(folder.id)}',
          );
          if (context.mounted) {
            await viewModel.loadContent();
          }
        },
        onLockTap: () => _lockAndGoCalculator(context, deps),
      ),
    ),
  );
}

String _viewerRouteForItem(VaultItemType type) {
  switch (type) {
    case VaultItemType.image:
      return AppRoutes.mediaViewer;
    case VaultItemType.video:
      return AppRoutes.videoPlayer;
    case VaultItemType.document:
      return AppRoutes.documentViewer;
  }
}

Widget _buildMediaViewerRoute(BuildContext context, GoRouterState state) {
  final item = state.extra;
  if (item is! VaultItem) {
    return _buildMissingRouteFallback(context, 'Không tìm thấy hình ảnh.');
  }
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<MediaViewerViewModel>(
    create: (_) => MediaViewerViewModel(
      item: item,
      mediaRepository: deps.mediaRepository,
      authRepository: deps.authRepository,
      settingsRepository: deps.settingsRepository,
      initialDarkCanvas: deps.settingsRepository.cachedSettings.darkMediaViewer,
    )..load(),
    child: Builder(
      builder: (context) => MediaViewerScreen(
        viewModel: context.read<MediaViewerViewModel>(),
        onDeleted: () => _popViewerOrGoVault(context),
      ),
    ),
  );
}

Widget _buildVideoPlayerRoute(BuildContext context, GoRouterState state) {
  final item = state.extra;
  if (item is! VaultItem) {
    return _buildMissingRouteFallback(context, 'Không tìm thấy video.');
  }
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<VideoPlayerViewModel>(
    create: (_) => VideoPlayerViewModel(
      item: item,
      mediaRepository: deps.mediaRepository,
      authRepository: deps.authRepository,
      storageService: deps.storageService,
      proxyService: deps.videoStreamProxyService,
    )..load(),
    child: Builder(
      builder: (context) => VideoPlayerScreen(
        viewModel: context.read<VideoPlayerViewModel>(),
        onDeleted: () => _popViewerOrGoVault(context),
      ),
    ),
  );
}

Widget _buildDocumentViewerRoute(BuildContext context, GoRouterState state) {
  final item = state.extra;
  if (item is! VaultItem) {
    return _buildMissingRouteFallback(context, 'Không tìm thấy tài liệu.');
  }
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<DocumentViewerViewModel>(
    create: (_) => DocumentViewerViewModel(
      item: item,
      mediaRepository: deps.mediaRepository,
      authRepository: deps.authRepository,
      nativeMediaService: deps.nativeMediaService,
    )..load(),
    child: Builder(
      builder: (context) => DocumentViewerScreen(
        viewModel: context.read<DocumentViewerViewModel>(),
        onDeleted: () => _popViewerOrGoVault(context),
      ),
    ),
  );
}

Widget _buildNoteEditorRoute(BuildContext context, GoRouterState state) {
  final parsed = _parseNoteRouteExtra(
    state.extra,
    state.uri.queryParameters,
  );
  if (parsed == null) {
    return _buildMissingRouteFallback(context, 'Không tìm thấy ghi chú.');
  }
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<NoteEditorViewModel>(
    create: (_) => NoteEditorViewModel(
      folderId: parsed.folderId,
      initialNote: parsed.note,
      noteRepository: deps.noteRepository,
    ),
    child: Builder(
      builder: (context) => NoteEditorScreen(
        viewModel: context.read<NoteEditorViewModel>(),
        onSavedOrDeleted: () => _popViewerOrGoVault(context),
      ),
    ),
  );
}

Widget _buildSettingsRoute(BuildContext context, GoRouterState state) {
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<SettingsViewModel>(
    create: (_) => SettingsViewModel(
      settingsRepository: deps.settingsRepository,
      folderRepository: deps.folderRepository,
      mediaRepository: deps.mediaRepository,
      noteRepository: deps.noteRepository,
      authRepository: deps.authRepository,
      backupService: deps.backupService,
      intruderRepository: deps.intruderRepository,
      iconSwitcher: deps.iconSwitcher,
      appUpdateService: deps.appUpdateService,
    )..load(),
    child: Builder(
      builder: (context) => SettingsScreen(
        viewModel: context.read<SettingsViewModel>(),
        onChangePinTap: () => _openPinConfigAndReload(
          context,
          route: '${AppRoutes.pinConfig}?mode=change',
          successMessage: 'Đã đổi mã PIN thành công.',
        ),
        onSetupDecoyPinTap: () => _openPinConfigAndReload(
          context,
          route: '${AppRoutes.pinConfig}?mode=decoy',
          successMessage: 'Đã thiết lập mã PIN Kho giả.',
        ),
        onIntruderLogsTap: () => _openIntruderLogsAndReload(context),
        onLockTap: () => _lockAndGoCalculator(context, deps),
      ),
    ),
  );
}

Future<void> _openPinConfigAndReload(
  BuildContext context, {
  required String route,
  required String successMessage,
}) async {
  final viewModel = context.read<SettingsViewModel>();
  final completed = await context.push<bool>(route);
  if (!context.mounted) return;
  await viewModel.load();
  if (completed == true) {
    viewModel.setStatus(successMessage);
  }
}

Future<void> _openIntruderLogsAndReload(BuildContext context) async {
  final viewModel = context.read<SettingsViewModel>();
  await context.push(AppRoutes.intruderLogs);
  if (context.mounted) {
    await viewModel.load();
  }
}

Widget _buildIntruderLogsRoute(BuildContext context, GoRouterState state) {
  final deps = context.read<AppDependencies>();
  return ChangeNotifierProvider<IntruderLogsViewModel>(
    create: (_) => IntruderLogsViewModel(
      intruderRepository: deps.intruderRepository,
    )..load(),
    child: Builder(
      builder: (context) => IntruderLogsScreen(
        viewModel: context.read<IntruderLogsViewModel>(),
      ),
    ),
  );
}

void _popViewerOrGoVault(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(AppRoutes.vault);
  }
}

({String folderId, VaultNote? note})? _parseNoteRouteExtra(
  Object? extra,
  Map<String, String> queryParameters,
) {
  if (extra is VaultNote) {
    return (folderId: extra.folderId, note: extra);
  }
  if (extra is Map) {
    final note = extra['note'] as VaultNote?;
    final folderId = (extra['folderId'] as String?) ?? note?.folderId;
    if (folderId != null && folderId.isNotEmpty) {
      return (folderId: folderId, note: note);
    }
  }
  final queryFolderId = queryParameters['folderId'];
  if (queryFolderId != null && queryFolderId.isNotEmpty) {
    return (folderId: queryFolderId, note: null);
  }
  return null;
}

Widget _buildMissingRouteFallback(BuildContext context, String message) {
  return Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => context.go(AppRoutes.vault),
        child: Text('$message Quay lại kho'),
      ),
    ),
  );
}

class _FolderDetailResolver extends StatelessWidget {
  const _FolderDetailResolver({required this.folderId});

  final String folderId;

  Future<VaultFolder?> _findFolder(BuildContext context) async {
    final deps = context.read<AppDependencies>();
    final folders = await deps.folderRepository.getAllFolders();
    for (final folder in folders) {
      if (folder.id == folderId) return folder;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<VaultFolder?>(
      future: _findFolder(context),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final folder = snapshot.data;
        if (folder == null) {
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.go(AppRoutes.vault),
                child: const Text('Không tìm thấy thư mục. Quay lại kho'),
              ),
            ),
          );
        }
        return _provideFolderDetailScreen(context, folder);
      },
    );
  }
}

PinConfigMode _parsePinConfigMode(String? raw) {
  switch (raw) {
    case 'change':
      return PinConfigMode.change;
    case 'recover':
      return PinConfigMode.recover;
    case 'decoy':
      return PinConfigMode.decoy;
    case 'initial':
    default:
      return PinConfigMode.initial;
  }
}

/// Default declarative router configuration for the application.
final GoRouter appRouter = createAppRouter();

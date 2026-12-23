import 'data/repositories/auth_repository.dart';
import 'data/repositories/folder_repository.dart';
import 'data/repositories/intruder_repository.dart';
import 'data/repositories/media_repository.dart';
import 'data/repositories/note_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/services/app_update_service.dart';
import 'data/services/backup_service.dart';
import 'data/services/crypto_service.dart';
import 'data/services/database_service.dart';
import 'data/services/icon_switcher_service.dart';
import 'data/services/intruder_camera_service.dart';
import 'data/services/native_media_service.dart';
import 'data/services/storage_service.dart';
import 'data/services/video_stream_proxy_service.dart';
import 'data/services/video_thumbnail_service.dart';

/// Application-wide dependency container for services and repositories.
class AppDependencies {
  final CryptoService cryptoService;
  final StorageService storageService;
  final DatabaseService databaseService;
  final BackupService backupService;
  final VideoStreamProxyService videoStreamProxyService;
  final VideoThumbnailPort videoThumbnailService;
  final NativeMediaPort nativeMediaService;
  final IntruderCameraPort intruderCamera;
  final IconSwitcherPort iconSwitcher;
  final AppUpdatePort appUpdateService;
  final SecureStoragePort secureStorage;
  final AuthRepository authRepository;
  final FolderRepository folderRepository;
  final MediaRepository mediaRepository;
  final NoteRepository noteRepository;
  final SettingsRepository settingsRepository;
  final IntruderRepository intruderRepository;

  /// Tracks whether an automatic in-app update check ran in the current session.
  bool hasCheckedUpdateThisSession = false;

  AppDependencies._({
    required this.cryptoService,
    required this.storageService,
    required this.databaseService,
    required this.backupService,
    required this.videoStreamProxyService,
    required this.videoThumbnailService,
    required this.nativeMediaService,
    required this.intruderCamera,
    required this.iconSwitcher,
    required this.appUpdateService,
    required this.secureStorage,
    required this.authRepository,
    required this.folderRepository,
    required this.mediaRepository,
    required this.noteRepository,
    required this.settingsRepository,
    required this.intruderRepository,
  });

  /// Creates the default dependency graph or accepts overrides for testing.
  factory AppDependencies({
    CryptoService? cryptoService,
    StorageService? storageService,
    DatabaseService? databaseService,
    BackupService? backupService,
    VideoStreamProxyService? videoStreamProxyService,
    VideoThumbnailPort? videoThumbnailService,
    NativeMediaPort? nativeMediaService,
    IntruderCameraPort? intruderCamera,
    IconSwitcherPort? iconSwitcher,
    AppUpdatePort? appUpdateService,
    SecureStoragePort? secureStorage,
    AuthRepository? authRepository,
    FolderRepository? folderRepository,
    MediaRepository? mediaRepository,
    NoteRepository? noteRepository,
    SettingsRepository? settingsRepository,
    IntruderRepository? intruderRepository,
  }) {
    final crypto = cryptoService ?? CryptoService();
    final storage = storageService ?? StorageService();
    final database = databaseService ?? DatabaseService();
    final backup = backupService ??
        BackupService(cryptoService: crypto, storageService: storage);
    final proxy = videoStreamProxyService ??
        VideoStreamProxyService(cryptoService: crypto);
    final thumbnail =
        videoThumbnailService ?? const MethodChannelVideoThumbnailService();
    final nativeMedia =
        nativeMediaService ?? const MethodChannelNativeMediaService();
    final secure = secureStorage ?? FlutterSecureStoragePort();
    final auth = authRepository ??
        AuthRepository(cryptoService: crypto, secureStorage: secure);

    return AppDependencies._(
      cryptoService: crypto,
      storageService: storage,
      databaseService: database,
      backupService: backup,
      videoStreamProxyService: proxy,
      videoThumbnailService: thumbnail,
      nativeMediaService: nativeMedia,
      intruderCamera: intruderCamera ?? CameraIntruderPort(),
      iconSwitcher: iconSwitcher ?? const MethodChannelIconSwitcher(),
      appUpdateService: appUpdateService ?? MethodChannelAppUpdateService(),
      secureStorage: secure,
      authRepository: auth,
      folderRepository: folderRepository ??
          FolderRepository(databaseService: database),
      mediaRepository: mediaRepository ??
          MediaRepository(
            databaseService: database,
            cryptoService: crypto,
            storageService: storage,
            thumbnailService: thumbnail,
            nativeMediaService: nativeMedia,
            sessionModeProvider: () => auth.activeMode,
          ),
      noteRepository: noteRepository ??
          NoteRepository(databaseService: database),
      settingsRepository: settingsRepository ?? SettingsRepository(),
      intruderRepository: intruderRepository ??
          IntruderRepository(
            cryptoService: crypto,
            storageService: storage,
          ),
    );
  }

  /// Locks the vault by clearing the master key, stopping proxy, closing DB, and cleaning temp cache.
  Future<void> lockVault() async {
    authRepository.lock();
    await videoStreamProxyService.stop();
    await databaseService.close();
    await storageService.clearTransientVaultTempFiles();
  }
}

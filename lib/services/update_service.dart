import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_file_plus/open_file_plus.dart';
import 'package:permission_handler/permission_handler.dart';

/// ‼️ НАЛАШТУЙ ЦІ ДВА ЗНАЧЕННЯ під свій GitHub-репозиторій ‼️
/// Наприклад, якщо посилання на реліз виглядає як
/// https://github.com/ruter/speed_draft/releases — то:
///   githubOwner = 'ruter'
///   githubRepo  = 'speed_draft'
class UpdateConfig {
  static const String githubOwner = 'Pechenka-cmd';
  static const String githubRepo = 'speed_draft';
}

class UpdateInfo {
  final String version; // напр. "1.2.0"
  final String releaseNotes;
  final String apkDownloadUrl;

  UpdateInfo({
    required this.version,
    required this.releaseNotes,
    required this.apkDownloadUrl,
  });
}

class UpdateService {
  static final UpdateService _instance = UpdateService._internal();
  factory UpdateService() => _instance;
  UpdateService._internal();

  /// Звертається до GitHub Releases API і перевіряє, чи є новіша версія,
  /// ніж та, що встановлена зараз. Повертає null, якщо оновлень немає.
  Future<UpdateInfo?> checkForUpdate() async {
    try {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      final String currentVersion = packageInfo.version; // напр. "1.0.0"

      final Uri url = Uri.parse(
        'https://api.github.com/repos/${UpdateConfig.githubOwner}/${UpdateConfig.githubRepo}/releases/latest',
      );
      final response = await http
          .get(url, headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        // 404 найчастіше означає, що релізів ще немає або репозиторій приватний
        return null;
      }

      final Map<String, dynamic> data = jsonDecode(response.body);
      final String tagName = (data['tag_name'] ?? '').toString();
      final String latestVersion =
          tagName.startsWith('v') ? tagName.substring(1) : tagName;

      if (latestVersion.isEmpty || !_isNewer(latestVersion, currentVersion)) {
        return null; // оновлень немає
      }

      // Шукаємо .apk серед прикріплених до релізу файлів (assets)
      final List assets = data['assets'] ?? [];
      final apkAsset = assets.firstWhere(
        (a) => (a['name'] ?? '').toString().endsWith('.apk'),
        orElse: () => null,
      );

      if (apkAsset == null) return null;

      return UpdateInfo(
        version: latestVersion,
        releaseNotes: (data['body'] ?? '').toString(),
        apkDownloadUrl: apkAsset['browser_download_url'],
      );
    } catch (_) {
      // Немає інтернету, GitHub недоступний тощо — просто мовчки ігноруємо
      return null;
    }
  }

  /// Порівнює дві версії у форматі "1.2.3"
  bool _isNewer(String remote, String local) {
    List<int> parse(String v) => v
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();

    final r = parse(remote);
    final l = parse(local);
    for (int i = 0; i < r.length || i < l.length; i++) {
      final int rv = i < r.length ? r[i] : 0;
      final int lv = i < l.length ? l[i] : 0;
      if (rv != lv) return rv > lv;
    }
    return false;
  }

  /// Завантажує .apk з GitHub і одразу відкриває системний інсталятор.
  /// [onProgress] викликається з числом від 0.0 до 1.0.
  Future<void> downloadAndInstall(
    String apkUrl, {
    Function(double)? onProgress,
  }) async {
    // На Android 8+ потрібен окремий дозвіл на встановлення з цього джерела
    await Permission.requestInstallPackages.request();

    final tempDir = await getTemporaryDirectory();
    final filePath = '${tempDir.path}/speed_draft_update.apk';
    final file = File(filePath);

    final request = http.Request('GET', Uri.parse(apkUrl));
    final response = await http.Client().send(request);
    final int total = response.contentLength ?? 0;
    int received = 0;

    final sink = file.openWrite();
    await response.stream.map((chunk) {
      received += chunk.length;
      if (total > 0) onProgress?.call(received / total);
      return chunk;
    }).pipe(sink);
    await sink.close();

    await OpenFile.open(filePath);
  }
}

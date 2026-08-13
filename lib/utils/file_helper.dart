import 'package:open_file_plus/open_file_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class FileHelper {
  static Future<void> openAttachedFile(String filePath) async {
    // Запитуємо дозвіл на читання файлів
    var status = await Permission.storage.request();
    
    if (status.isGranted || status.isLimited) {
      final result = await OpenFile.open(filePath);
      if (result.type != ResultType.done) {
        print('Не вдалося відкрити файл: ${result.message}');
      }
    } else {
      print('Немає дозволу для доступу до файлу.');
    }
  }
}
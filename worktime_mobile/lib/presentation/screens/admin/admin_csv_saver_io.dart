import 'dart:io';

Future<String> saveCsvBytes({
  required String filename,
  required List<int> bytes,
}) async {
  Directory targetDir = Directory.systemTemp;
  final home = Platform.environment['HOME'];
  if (home != null && home.isNotEmpty) {
    final downloads = Directory('$home/Downloads');
    if (await downloads.exists()) {
      targetDir = downloads;
    }
  }
  final separator = Platform.pathSeparator;
  final file = File('${targetDir.path}$separator$filename');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

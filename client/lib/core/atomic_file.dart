/// File replacement helpers shared by local persistence and archive writers.
library;

import 'dart:io';

int _backupCounter = 0;

/// Replace [destination] with an already-written [staged] file.
///
/// On Android/POSIX a direct rename atomically replaces an existing file. If
/// the platform refuses to rename over an existing target (Windows), the old
/// file is moved aside first and restored if installing the new file fails.
Future<void> replaceFile(File staged, File destination) async {
  if (!await staged.exists()) {
    throw FileSystemException('暂存文件不存在', staged.path);
  }
  final type = await FileSystemEntity.type(
    destination.path,
    followLinks: false,
  );
  if (type != FileSystemEntityType.notFound &&
      type != FileSystemEntityType.file) {
    throw FileSystemException('目标不是普通文件', destination.path);
  }
  try {
    await staged.rename(destination.path);
    return;
  } on FileSystemException {
    if (!await destination.exists()) rethrow;
  }

  final stamp = DateTime.now().microsecondsSinceEpoch;
  final backup = File(
    '${destination.path}.themeshift-backup-$stamp-${_backupCounter++}',
  );
  await destination.rename(backup.path);
  try {
    await staged.rename(destination.path);
  } catch (_) {
    try {
      if (await destination.exists()) await destination.delete();
    } catch (_) {}
    try {
      await backup.rename(destination.path);
    } catch (_) {}
    rethrow;
  }
  try {
    await backup.delete();
  } catch (_) {}
}

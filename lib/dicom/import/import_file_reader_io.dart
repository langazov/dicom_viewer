import 'dart:io';
import 'dart:typed_data';

import 'package:dicom_viewer/dicom/import/dicom_import_source.dart';

/// Returns null when the file cannot be read.
Uint8List? readImportFileBytesSync(String path) {
  try {
    return File(path).readAsBytesSync();
  } on FileSystemException {
    return null;
  }
}

Future<List<DicomImportSource>> listImportDirectorySources(String path) async {
  final directory = Directory(path);
  final sources = <DicomImportSource>[];

  await for (final entity in directory.list(
    recursive: true,
    followLinks: false,
  )) {
    if (entity is! File) {
      continue;
    }
    if (_shouldIgnorePath(entity.path)) {
      continue;
    }

    sources.add(DicomImportSource(filePath: entity.path));
  }

  sources.sort((left, right) => left.filePath.compareTo(right.filePath));
  return sources;
}

bool _shouldIgnorePath(String path) {
  final normalizedPath = path.replaceAll(r'\', '/');
  final segments = normalizedPath.split('/');
  if (segments.any((segment) => segment == '__MACOSX')) {
    return true;
  }
  final fileName = segments.isEmpty ? normalizedPath : segments.last;
  if (fileName.isEmpty) {
    return true;
  }
  final lowerName = fileName.toLowerCase();
  return fileName.startsWith('.') ||
      lowerName == 'thumbs.db' ||
      lowerName == 'desktop.ini';
}

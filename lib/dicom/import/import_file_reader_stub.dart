import 'dart:typed_data';

import 'package:dicom_viewer/dicom/import/dicom_import_source.dart';

/// Returns null when the file cannot be read.
Uint8List? readImportFileBytesSync(String path) => null;

Future<List<DicomImportSource>> listImportDirectorySources(String path) {
  throw UnsupportedError('Recursive folder import is not available here.');
}

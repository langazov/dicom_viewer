import 'dart:typed_data';

/// A file to import: either its content, or only a path to read it from.
///
/// Leave [bytes] out where the file system is accessible. Files are then read
/// one at a time by the import isolate instead of all being held in memory and
/// copied to it.
class DicomImportSource {
  const DicomImportSource({required this.filePath, this.bytes});

  final String filePath;
  final Uint8List? bytes;
}

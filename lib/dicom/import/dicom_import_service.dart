import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/dicom/import/dicom_import_source.dart';
import 'package:dicom_viewer/dicom/import/import_file_reader.dart';
import 'package:dicom_viewer/dicom/parsing/dicom_parser.dart';
import 'package:dicom_viewer/dicom/parsing/parsed_dicom_file.dart';

class DicomImportService {
  const DicomImportService({this.parser = const DicomParser()});

  final DicomParser parser;

  DicomImportResult importSources(Iterable<DicomImportSource> sources) {
    final parsedFiles = <ParsedDicomFile>[];
    final skippedFiles = <DicomImportFailure>[];

    for (final source in sources) {
      if (_shouldIgnoreSource(source)) {
        continue;
      }
      final bytes = source.bytes ?? readImportFileBytesSync(source.filePath);
      if (bytes == null) {
        skippedFiles.add(
          DicomImportFailure(
            filePath: source.filePath,
            reason: 'File could not be read.',
          ),
        );
        continue;
      }
      final result = parser.parseBytes(bytes, filePath: source.filePath);
      final file = result.file;
      if (file == null) {
        final error = result.error ?? 'Unknown DICOM import error.';
        if (_isNonImageDicomObject(error)) {
          continue;
        }
        skippedFiles.add(
          DicomImportFailure(filePath: source.filePath, reason: error),
        );
      } else {
        parsedFiles.add(file);
      }
    }

    return DicomImportResult(
      patients: _groupPatients(parsedFiles),
      skippedFiles: skippedFiles,
    );
  }

  bool _shouldIgnoreSource(DicomImportSource source) {
    final normalizedPath = source.filePath.replaceAll(r'\', '/');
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

  bool _isNonImageDicomObject(String error) {
    const nonImageAttributes = [
      'Rows',
      'Columns',
      'SamplesPerPixel',
      'BitsAllocated',
      'BitsStored',
      'HighBit',
      'PixelRepresentation',
      'PhotometricInterpretation',
    ];
    return error.startsWith('Missing required DICOM attribute ') &&
        nonImageAttributes.any(error.contains);
  }

  List<DicomPatient> _groupPatients(List<ParsedDicomFile> parsedFiles) {
    final byPatient = <String, List<ParsedDicomFile>>{};

    for (final file in parsedFiles) {
      byPatient.putIfAbsent(file.patientId, () => []).add(file);
    }

    return byPatient.entries
        .map((entry) {
          final patientFiles = entry.value;
          patientFiles.sort(_compareParsedFiles);

          return DicomPatient(
            id: entry.key,
            displayName: patientFiles.first.patientName,
            studies: _groupStudies(patientFiles),
          );
        })
        .toList(growable: false);
  }

  List<DicomStudy> _groupStudies(List<ParsedDicomFile> patientFiles) {
    final byStudy = <String, List<ParsedDicomFile>>{};

    for (final file in patientFiles) {
      byStudy.putIfAbsent(file.studyInstanceUid, () => []).add(file);
    }

    return byStudy.entries
        .map((entry) {
          final studyFiles = entry.value;
          studyFiles.sort(_compareParsedFiles);

          return DicomStudy(
            instanceUid: entry.key,
            description: studyFiles.first.studyDescription,
            studyDate: studyFiles.first.studyDate,
            series: _groupSeries(studyFiles),
          );
        })
        .toList(growable: false);
  }

  List<DicomSeries> _groupSeries(List<ParsedDicomFile> studyFiles) {
    final bySeries = <String, List<ParsedDicomFile>>{};

    for (final file in studyFiles) {
      bySeries.putIfAbsent(file.seriesInstanceUid, () => []).add(file);
    }

    return bySeries.entries
        .map((entry) {
          final seriesFiles = entry.value;
          seriesFiles.sort(_compareParsedFiles);

          return DicomSeries(
            instanceUid: entry.key,
            description: seriesFiles.first.seriesDescription,
            modality: seriesFiles.first.modality,
            instances: seriesFiles
                .map((file) => file.instance)
                .toList(growable: false),
          );
        })
        .toList(growable: false);
  }

  int _compareParsedFiles(ParsedDicomFile left, ParsedDicomFile right) {
    final leftNumber = left.instance.instanceNumber;
    final rightNumber = right.instance.instanceNumber;
    if (leftNumber != null && rightNumber != null) {
      final comparison = leftNumber.compareTo(rightNumber);
      if (comparison != 0) {
        return comparison;
      }
    }

    return left.filePath.compareTo(right.filePath);
  }
}

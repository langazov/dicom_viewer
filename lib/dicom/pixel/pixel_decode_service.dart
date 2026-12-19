import 'package:dicom_viewer/dicom/domain/dicom_models.dart';
import 'package:dicom_viewer/dicom/pixel/decoded_slice.dart';
import 'package:dicom_viewer/dicom/pixel/pixel_decoder.dart';

/// Least-recently-used cache of decoded slices, keyed by SOP Instance UID.
///
/// Decoding does not depend on window/level, so neither does the key.
class DecodedSliceCache {
  DecodedSliceCache({this.maxEntries = 64});

  final int maxEntries;

  // Map literals keep insertion order: the first key is the oldest.
  final Map<String, DecodedSlice> _entries = {};

  DecodedSlice? get(String sopInstanceUid) {
    final value = _entries.remove(sopInstanceUid);
    if (value != null) {
      _entries[sopInstanceUid] = value;
    }
    return value;
  }

  void put(String sopInstanceUid, DecodedSlice slice) {
    _entries.remove(sopInstanceUid);
    _entries[sopInstanceUid] = slice;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void invalidate(String sopInstanceUid) {
    _entries.remove(sopInstanceUid);
  }

  void clear() {
    _entries.clear();
  }

  int get size => _entries.length;
}

class PixelDecodeService {
  PixelDecodeService({
    DecodedSliceCache? cache,
    PixelDecoder decoder = const PixelDecoder(),
  }) : _cache = cache ?? DecodedSliceCache(),
       _decoder = decoder;

  final DecodedSliceCache _cache;
  final PixelDecoder _decoder;

  DecodedSlice decode(DicomInstance instance) {
    final cacheKey = instance.sopInstanceUid;
    final cached = _cache.get(cacheKey);
    if (cached != null) {
      return cached;
    }
    final bytes = instance.pixelDataBytes;
    if (bytes == null) {
      throw const PixelDecodeException('Selected instance has no Pixel Data.');
    }
    final metadata = instance.metadata;
    final pixelData = metadata.pixelData;
    final DecodedSlice decoded;
    if (pixelData.isColor) {
      decoded = _decoder.decodeNativeColor(
        metadata: metadata,
        pixelBytes: bytes,
      );
    } else if (pixelData.isPaletteColor) {
      decoded = _decoder.decodePaletteColor(
        metadata: metadata,
        pixelBytes: bytes,
        lut: instance.paletteLut,
      );
    } else {
      decoded = _decoder.decodeNativeGrayscale16(
        metadata: metadata,
        pixelBytes: bytes,
      );
    }
    _cache.put(cacheKey, decoded);
    return decoded;
  }

  void invalidate(String sopInstanceUid) {
    _cache.invalidate(sopInstanceUid);
  }

  void clear() {
    _cache.clear();
  }
}

import 'dart:math';

final Random _random = Random();

/// Returns a file name that is unique for this upload while keeping the
/// original base name and extension, e.g. `poster.jpg` ->
/// `poster_1767225600000_3f9a.jpg`.
///
/// Image replacements are sent with this name so that a backend which
/// derives the stored object key from the uploaded file name produces a new
/// object (and therefore a new URL) for every replacement. A new URL is the
/// only safe way to make browsers and the Flutter image cache load the new
/// image: the URL itself is never modified (no cache-busting query strings,
/// which would break signed S3 URLs). Backends that generate their own keys
/// are unaffected.
String uniqueUploadFileName(String original, {DateTime? now, Random? random}) {
  final name = original.trim().split(RegExp(r'[\\/]')).last;
  final dot = name.lastIndexOf('.');
  final hasExtension = dot > 0 && dot < name.length - 1;
  final rawBase = hasExtension ? name.substring(0, dot) : name;
  final extension = hasExtension ? name.substring(dot) : '';
  var base = rawBase.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
  base = base.replaceAll(RegExp(r'_+'), '_').replaceAll(RegExp(r'^_|_$'), '');
  if (base.isEmpty) base = 'image';
  if (base.length > 60) base = base.substring(0, 60);
  final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final salt =
      (random ?? _random).nextInt(0x10000).toRadixString(16).padLeft(4, '0');
  final safeExtension = extension.replaceAll(RegExp(r'[^A-Za-z0-9.]'), '');
  return '${base}_${stamp}_$salt$safeExtension';
}

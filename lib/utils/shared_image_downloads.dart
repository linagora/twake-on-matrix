import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:twake_chat/utils/needs_original_image.dart';

/// Downloads images, once per address however many widgets wait for it.
///
/// The HTTP client lives as long as downloads are running, so that a list of
/// images reuses its connections instead of opening one per image.
class SharedImageDownloads {
  SharedImageDownloads._();

  static final instance = SharedImageDownloads._();

  static const _timeout = Duration(seconds: 30);

  /// Leaves time to ask for the original again within [_timeout].
  static const _thumbnailTimeout = Duration(seconds: 10);

  /// A smaller image is not worth a second request.
  static const _heavyBytes = 100 * 1024;

  /// An image that does not tell what it is by then keeps its original.
  static const _maxHeadBytes = 64 * 1024;

  final Map<_Address, _Download> _running = {};
  http.Client? _client;

  /// The caller must [SharedImageDownload.leave] once it stops waiting.
  ///
  /// When [uri] turns out to be heavy, not animated and not transparent, the
  /// rest of it is dropped for [thumbnail]. Servers do not all keep a thumbnail
  /// animated, and nothing tells an animated image before its first bytes.
  SharedImageDownload join(Uri uri, {Uri? thumbnail}) {
    final address = (uri: uri, thumbnail: thumbnail);
    final download = _running[address] ??= _start(address);
    download.waiting++;
    return SharedImageDownload._(
      download,
      onLeave: () {
        if (--download.waiting > 0) return;
        download.abort();
        _forget(address, download);
      },
    );
  }

  _Download _start(_Address address) {
    final download = _Download();
    download.response = _get(
      address,
      download,
    ).whenComplete(() => _forget(address, download));
    return download;
  }

  void _forget(_Address address, _Download download) {
    if (!identical(_running[address], download)) return;
    _running.remove(address);
    if (_running.isNotEmpty) return;
    _client?.close();
    _client = null;
  }

  // A timeout only stops waiting: the abort closes the stalled connection.
  Future<http.Response> _get(_Address address, _Download download) async {
    try {
      return await _choose(address, download).timeout(_timeout);
    } on TimeoutException {
      download.abort();
      rethrow;
    }
  }

  Future<http.Response> _choose(_Address address, _Download download) async {
    final original = await _send(address.uri, download);
    final thumbnail = address.thumbnail;
    if (thumbnail == null || !_isHeavy(original)) {
      return http.Response.fromStream(original);
    }

    final body = BytesBuilder(copy: false);
    final chunks = StreamIterator(original.stream);
    bool? needsOriginal;
    while (await chunks.moveNext()) {
      body.add(chunks.current);
      needsOriginal ??= _needsOriginal(body);
      if (needsOriginal != false) continue;

      unawaited(chunks.cancel());
      return _getThumbnail(thumbnail, address.uri, download);
    }
    return http.Response.bytes(body.takeBytes(), original.statusCode);
  }

  static bool _isHeavy(http.StreamedResponse image) =>
      image.statusCode == 200 && (image.contentLength ?? 0) > _heavyBytes;

  static bool? _needsOriginal(BytesBuilder body) =>
      needsOriginalImage(body.toBytes()) ??
      (body.length >= _maxHeadBytes ? true : null);

  Future<http.Response> _getThumbnail(
    Uri thumbnail,
    Uri original,
    _Download download,
  ) async {
    final giveUp = Completer<void>();
    try {
      final small = await _send(
        thumbnail,
        download,
        giveUp: giveUp.future,
      ).then(http.Response.fromStream).timeout(_thumbnailTimeout);
      if (small.statusCode == 200) {
        download.isThumbnail = true;
        return small;
      }
    } on Exception catch (_) {
      // A timeout only stops waiting: this closes the stalled thumbnail alone.
      giveUp.complete();
      // The original may still load. An aborted download throws again below.
    }
    return http.Response.fromStream(await _send(original, download));
  }

  Future<http.StreamedResponse> _send(
    Uri uri,
    _Download download, {
    Future<void>? giveUp,
  }) async {
    final abort = download.abortTrigger;
    // Nobody waits any more: do not open a client for the next request.
    if (abort.isCompleted) throw http.RequestAbortedException(uri);
    return (_client ??= http.Client()).send(
      http.AbortableRequest(
        'GET',
        uri,
        abortTrigger: giveUp == null
            ? abort.future
            : Future.any([abort.future, giveUp]),
      ),
    );
  }
}

typedef _Address = ({Uri uri, Uri? thumbnail});

/// One widget's share in a download.
class SharedImageDownload {
  SharedImageDownload._(this._download, {required void Function() onLeave})
    : _onLeave = onLeave;

  final _Download _download;
  final void Function() _onLeave;
  bool _left = false;

  Future<http.Response> get response => _download.response;

  /// Once [response] is there: whether it is the thumbnail.
  bool get isThumbnail => _download.isThumbnail;

  /// Aborts the download when nobody else waits for it.
  void leave() {
    if (_left) return;
    _left = true;
    _onLeave();
  }
}

class _Download {
  final abortTrigger = Completer<void>();
  late final Future<http.Response> response;
  int waiting = 0;
  bool isThumbnail = false;

  void abort() {
    if (!abortTrigger.isCompleted) abortTrigger.complete();
  }
}

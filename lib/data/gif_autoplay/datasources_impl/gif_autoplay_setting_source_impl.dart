import 'package:matrix/matrix.dart';
import 'package:rxdart/rxdart.dart';
import 'package:twake_chat/data/gif_autoplay/models/gif_autoplay_content.dart';
import 'package:twake_chat/domain/gif_autoplay/exceptions/gif_autoplay_exception.dart';
import 'package:twake_chat/domain/gif_autoplay/sources/gif_autoplay_setting_source.dart';

class GifAutoplaySettingSourceImpl implements GifAutoplaySettingSource {
  const GifAutoplaySettingSourceImpl(this._client);

  final Client? _client;

  static const _content = GifAutoplayContent();

  @override
  Stream<bool?> watch() => _watch().distinct();

  Stream<bool?> _watch() async* {
    final client = _client;
    if (client == null) {
      yield null;
      return;
    }
    await client.accountDataLoading?.then((_) {}, onError: (_) {});
    yield* client.onSync.stream
        .where(
          (update) =>
              update.accountData?.any(
                (data) => data.type == GifAutoplayContent.type,
              ) ??
              false,
        )
        .map((_) => _saved(client))
        .startWith(_saved(client));
  }

  bool? _saved(Client client) =>
      _content.read(client.accountData[GifAutoplayContent.type]?.content);

  @override
  Future<void> save({required bool enabled}) async {
    final client = _client;
    if (client == null || client.prevBatch == null) {
      throw const GifAutoplaySaveFailed();
    }
    try {
      await client.setAccountData(
        client.userID!,
        GifAutoplayContent.type,
        _content.write(enabled: enabled),
      );
    } on Exception catch (exception, stackTrace) {
      Logs().w('GifAutoplaySettingSourceImpl::save', exception, stackTrace);
      throw const GifAutoplaySaveFailed();
    }
  }
}

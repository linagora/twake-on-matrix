import 'package:matrix/matrix.dart';
import 'package:rxdart/rxdart.dart';
import 'package:twake_chat/data/translation/models/auto_translate_content.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/domain/translation/sources/auto_translate_setting_source.dart';

class AutoTranslateSettingSourceImpl implements AutoTranslateSettingSource {
  const AutoTranslateSettingSourceImpl(this._client);

  final Client? _client;

  static const _content = AutoTranslateContent();

  @override
  Stream<AutoTranslateSetting> watch() => _watch().distinct();

  Stream<AutoTranslateSetting> _watch() async* {
    final client = _client;
    if (client == null) {
      yield const AutoTranslateSetting.off();
      return;
    }
    await client.accountDataLoading;
    yield* client.onSync.stream
        .where(
          (update) =>
              update.accountData?.any(
                (data) => data.type == AutoTranslateContent.type,
              ) ??
              false,
        )
        .map((_) => _saved(client))
        .startWith(_saved(client));
  }

  AutoTranslateSetting _saved(Client client) =>
      _content.read(client.accountData[AutoTranslateContent.type]?.content);

  @override
  Future<void> save(AutoTranslateSetting setting) async {
    final client = _client;
    if (client == null || client.prevBatch == null) {
      throw const AutoTranslateSaveFailed();
    }
    try {
      await client.setAccountData(
        client.userID!,
        AutoTranslateContent.type,
        _content.write(setting),
      );
    } on Exception catch (exception, stackTrace) {
      Logs().w('AutoTranslateSettingSourceImpl::save', exception, stackTrace);
      throw const AutoTranslateSaveFailed();
    }
  }
}

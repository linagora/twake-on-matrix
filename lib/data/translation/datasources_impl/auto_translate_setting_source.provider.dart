import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source_impl.dart';
import 'package:twake_chat/domain/translation/sources/auto_translate_setting_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'auto_translate_setting_source.provider.g.dart';

@Riverpod(keepAlive: true)
AutoTranslateSettingSource autoTranslateSettingSource(Ref ref) =>
    AutoTranslateSettingSourceImpl(ref.watch(activeMatrixClientProvider));

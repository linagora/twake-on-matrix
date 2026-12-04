import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source.provider.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';

part 'auto_translate_setting_provider.g.dart';

@Riverpod(keepAlive: true)
Stream<AutoTranslateSetting> autoTranslateSetting(Ref ref) =>
    ref.watch(autoTranslateSettingSourceProvider).watch();

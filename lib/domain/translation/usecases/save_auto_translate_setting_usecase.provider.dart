import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source.provider.dart';
import 'package:twake_chat/domain/translation/usecases/save_auto_translate_setting_usecase.dart';

part 'save_auto_translate_setting_usecase.provider.g.dart';

@riverpod
SaveAutoTranslateSettingUseCase saveAutoTranslateSettingUseCase(Ref ref) =>
    SaveAutoTranslateSettingUseCase(
      ref.watch(autoTranslateSettingSourceProvider),
    );

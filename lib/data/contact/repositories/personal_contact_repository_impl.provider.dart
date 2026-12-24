import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/contact/datasources_impl/personal_contact_datasource_impl.provider.dart';
import 'package:twake_chat/data/contact/repositories/personal_contact_repository_impl.dart';
import 'package:twake_chat/domain/contact/repositories/personal_contact_repository.dart';

part 'personal_contact_repository_impl.provider.g.dart';

@Riverpod(keepAlive: true)
PersonalContactRepository personalContactRepository(Ref ref) =>
    PersonalContactRepositoryImpl(ref.watch(personalContactDatasourceProvider));

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/contact/datasources/personal_contact_datasource.dart';
import 'package:twake_chat/data/contact/datasources_impl/personal_contact_datasource_impl.dart';
import 'package:twake_chat/data/network/dio_client.provider.dart';

part 'personal_contact_datasource_impl.provider.g.dart';

@Riverpod(keepAlive: true)
PersonalContactDatasource personalContactDatasource(Ref ref) =>
    PersonalContactDatasourceImpl(ref.watch(tomDioClientProvider));

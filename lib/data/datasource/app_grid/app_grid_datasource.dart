import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';

abstract class AppGridDatasource {
  Future<LinagoraApplications> getApplications();
}

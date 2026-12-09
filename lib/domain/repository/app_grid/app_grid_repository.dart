import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';

abstract class AppGridRepository {
  Future<LinagoraApplications> getApplications();
}

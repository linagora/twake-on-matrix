import 'package:twake_chat/domain/contact/entities/personal_contact.dart';

abstract class PersonalContactRepository {
  Future<PersonalContact?> findByMatrixId(String matrixId);

  Future<void> rename(PersonalContact contact, String name);
}

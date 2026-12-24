import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/domain/contact/exceptions/personal_contact_exception.dart';
import 'package:twake_chat/domain/contact/repositories/personal_contact_repository.dart';

class RenameContactUseCase {
  const RenameContactUseCase(this._repository);

  final PersonalContactRepository _repository;

  Future<String?> execute(PersonalContact contact, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > PersonalContact.maxNameLength) {
      throw const InvalidContactNameException();
    }
    if (trimmed == contact.displayName.trim()) return null;
    await _repository.rename(contact, trimmed);
    return trimmed;
  }
}

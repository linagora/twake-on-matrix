import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/contact/exceptions/personal_contact_exception.dart';
import 'package:twake_chat/domain/contact/usecases/rename_contact_usecase.dart';

import '../fakes/fake_personal_contact_repository.dart';

void main() {
  late FakePersonalContactRepository repository;
  late RenameContactUseCase useCase;

  setUp(() {
    repository = FakePersonalContactRepository(bobContact);
    useCase = RenameContactUseCase(repository);
  });

  test('trims the outer spaces and keeps the inner ones', () async {
    final saved = await useCase.execute(bobContact, '  Robert  de  Niro ');

    expect(saved, 'Robert  de  Niro');
    expect(repository.renames, ['Robert  de  Niro']);
  });

  for (final name in ['', '   ']) {
    test('rejects the blank name "$name"', () async {
      await expectLater(
        useCase.execute(bobContact, name),
        throwsA(isA<InvalidContactNameException>()),
      );
      expect(repository.renames, isEmpty);
    });
  }

  test('accepts 100 characters', () async {
    expect(await useCase.execute(bobContact, 'a' * 100), 'a' * 100);
  });

  test('rejects 101 characters', () async {
    await expectLater(
      useCase.execute(bobContact, 'a' * 101),
      throwsA(isA<InvalidContactNameException>()),
    );
    expect(repository.renames, isEmpty);
  });

  test('writes nothing when the name is unchanged', () async {
    expect(await useCase.execute(bobContact, ' Bob Old '), isNull);
    expect(repository.renames, isEmpty);
  });
}

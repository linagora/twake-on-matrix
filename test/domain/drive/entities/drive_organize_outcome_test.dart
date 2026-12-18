import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';

void main() {
  for (final (path, folder) in <(String, String?)>[
    ('', null),
    ('/a.png', DriveOrganizedFile.rootFolder),
    ('/Work/a.png', 'Work'),
    ('/Work/2026/a.png', '2026'),
  ]) {
    test('a file at "$path" is in the folder $folder', () {
      expect(DriveOrganizedFile(name: 'a.png', path: path).folderName, folder);
    });
  }
}

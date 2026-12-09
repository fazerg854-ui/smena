import 'package:flutter_test/flutter_test.dart';
import 'package:stroy_smena/src/models/profile.dart';

void main() {
  test('роли разбираются из строк', () {
    expect(UserRole.fromString('engineer'), UserRole.engineer);
    expect(UserRole.fromString('manager'), UserRole.manager);
    expect(UserRole.fromString('employee'), UserRole.employee);
    expect(UserRole.fromString(null), UserRole.employee);
    expect(UserRole.fromString('unknown'), UserRole.employee);
  });
}

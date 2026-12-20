import 'package:flutter_test/flutter_test.dart';
import 'package:hessa_app/core/ui.dart';

void main() {
  test('a bad lesson price is explained, not shown as 23514', () {
    final e = Exception(
        'PostgrestException(message: new row for relation "lesson_groups" violates check '
        'constraint "lesson_groups_price_range", code: 23514, details: Failing row contains ...)');
    expect(friendlyError(e), 'السعر لازم يكون بين 50 و1000 جنيه.');
  });

  test('any other check constraint gets a plain sentence', () {
    final e = Exception('PostgrestException(message: violates check constraint "something_else", code: 23514)');
    expect(friendlyError(e), contains('قواعد المنصة'));
  });

  test('duplicate, missing row and permission errors are named', () {
    expect(friendlyError(Exception('PostgrestException(code: 23505)')), contains('مسجّلة قبل كده'));
    expect(friendlyError(Exception('PostgrestException(code: 23503)')), contains('مرتبطة بيها'));
    expect(friendlyError(Exception('PostgrestException(code: 42501)')), contains('صلاحية'));
  });

  test('the app error codes still win', () {
    expect(friendlyError(Exception('P0001: insufficient_credit')), contains('رصيد'));
    expect(friendlyError(Exception('group_full')), contains('اكتملت'));
  });
}

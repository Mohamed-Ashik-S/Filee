import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

import 'library.dart';

void main() {
  final manipur = byId('manipur-old-age-pension');
  List<DrawOp> opsFor(String id, String value) => layoutAnswers(manipur, {id: value}).where((o) => o.fieldId == id).toList();

  test('split text into cell rows', () {
    expect(splitForCells('12 MG ROAD JAIPUR', 10), ['12 MG ROAD', 'JAIPUR']);
    expect(splitForCells('ABCDEFGH XY', 5), ['ABCDE', 'FGH', 'XY']);
  });

  test('tick boxes, cells and free text', () {
    final tick = opsFor('gender', 'Female').single as TickOp;
    expect(tick.box, manipur.fields.firstWhere((f) => f.id == 'gender').optionBoxes['Female']);

    final dob = opsFor('dob', '15/03/1950').single as CellsOp;
    expect(dob.text, '15031950');
    expect(dob.count, 8);

    expect(opsFor('full_name', 'RAMESH KUMAR').single, isA<FittedOp>());

    // address goes row by row in the cells, and freely across the rows when it is too long
    expect(opsFor('address', '12 MG Road Jaipur').map((o) => (o as CellsOp).text), ['12 MG ROAD', 'JAIPUR']);
    expect(opsFor('address', 'House 1234 Very Long Street Name Near The Old Temple Jaipur').single, isA<FittedOp>());

    // more digits than printed cells: still one per slot
    expect((opsFor('bank_account', '123456789012345678').single as CellsOp).count, 18);
  });

  test('placeholders are erased first', () {
    final ops = layoutAnswers(byId('au-withdrawal-slip'), {'date': '30/11/2026'});
    expect(ops.first, isA<EraseOp>());
  });
}

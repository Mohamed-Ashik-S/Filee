// Forms fetched from the internet: the hand-made maps, matching a spoken name, the download
// check, and the new derived values (tax year, totals, copies) and PAN check they rely on.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:fillyyy/agent_core.dart';
import 'package:fillyyy/format.dart';
import 'package:fillyyy/models.dart';
import 'package:fillyyy/online_forms.dart';

class NoUi implements AgentUi {
  @override Future<void> openForm(FormDef form) async {}
  @override Future<void> requestPhoto() async {}
  @override Future<void> findFormOnline(String name) async {}
  @override Future<void> refresh(String fieldId) async {}
  @override Future<void> openKeypad(FieldDef f) async {}
  @override Future<void> showConfirm(List<FieldDef> fields) async {}
  @override Future<void> showGuide(FieldDef f) async {}
  @override Future<void> setLang(String lang) async {}
  @override Future<void> showReview() async {}
  @override Future<void> finish() async {}
}

List<OnlineForm> loadAll() => [
      for (final id in onlineFormIds) OnlineForm(jsonDecode(File('assets/online/$id.json').readAsStringSync()) as Map),
    ];

void main() {
  final forms = loadAll();
  FormDef form(String id) => forms.firstWhere((f) => f.id == id).toForm(Uint8List(0));

  test('every map is well formed: boxes on the page, unique ids, derived values from real fields', () {
    for (final o in forms) {
      expect(o.sha256, matches(RegExp(r'^[0-9a-f]{64}$')), reason: o.id);
      expect(o.url.startsWith('https://') && o.page.startsWith('https://'), true, reason: o.id);
      expect(o.steps, isNotEmpty, reason: o.id);
      final f = o.toForm(Uint8List(0));
      expect(f.fields.map((x) => x.id).toSet().length, f.fields.length, reason: o.id);
      for (final x in f.fields) {
        final b = x.box!;
        expect(b.x >= 0 && b.y >= 0 && b.x + b.w <= 1 && b.y + b.h <= 1 && b.w > 0 && b.h > 0, true, reason: '${o.id}.${x.id}');
        if (x.derive != null) expect(isAuto(f, x), true, reason: '${o.id}.${x.id} is worked out from fields that exist');
      }
    }
  });

  test('a spoken name finds the right form, and other forms are left alone', () {
    expect(matchOnline('Form 121', forms)?.id, 'form-121');
    expect(matchOnline('15G form for my FD', forms)?.id, 'form-121');
    expect(matchOnline('फ़ॉर्म 121', forms)?.id, 'form-121');
    expect(matchOnline('bank nominee form', forms)?.id, 'nomination-da1');
    expect(matchOnline('DA1', forms)?.id, 'nomination-da1');
    expect(matchOnline('HDFC withdrawal slip', forms), null);
    expect(matchOnline('form 1210', forms), null);
  });

  test('only a real PDF counts as downloaded', () async {
    final pdf = Uint8List.fromList(utf8.encode('%PDF-1.5 rest'));
    Future<Uint8List?> get(http.Response r) => downloadPdf('https://example.org/f.pdf', client: MockClient((_) async => r));
    expect(await get(http.Response.bytes(pdf, 200)), pdf);
    expect(await get(http.Response('<html>blocked</html>', 200)), null);
    expect(await get(http.Response.bytes(pdf, 403)), null);
    expect(await downloadPdf('https://example.org/f.pdf', client: MockClient((_) async => throw const SocketException('offline'))), null);
  });

  test('tax year, totals and copied answers are worked out, not asked', () async {
    expect(taxYear(DateTime(2026, 12, 13)), '2026-27');
    expect(taxYear(DateTime(2027, 3, 31)), '2026-27');
    expect(taxYear(DateTime(2027, 4, 1)), '2027-28');
    expect(taxYear(DateTime(2099, 6, 1)), '2099-00');

    final f121 = form('form-121');
    final s = Session([])..heard.add('mera naam Ramesh Kumar hai, FD ka byaaj, Chennai');
    openFormIn(s, f121);
    expect(s.answers['tax_year'], taxYear());
    expect(s.answers['decl_tax_year'], taxYear());
    expect(s.answers['date'], todayDdMmYyyy());
    final ui = NoUi();
    await execTool(s, 'set_fields', {'fields': [{'field_id': 'full_name', 'value': 'Ramesh Kumar'}, {'field_id': 'income_amount', 'value': '40000'}]}, ui);
    expect(s.answers['decl_name'], 'RAMESH KUMAR');
    expect(s.answers['sign_name'], 'RAMESH KUMAR');
    expect(s.answers['declared_total'], '40000', reason: 'nothing filed earlier: the total is this income');
    await execTool(s, 'set_fields', {'fields': [{'field_id': 'filed_amount', 'value': '15000'}]}, ui);
    expect(s.answers['declared_total'], '55000');
    await execTool(s, 'clear_field', {'field_id': 'filed_amount'}, ui);
    expect(s.answers['declared_total'], '40000');
    final r = await execTool(s, 'set_fields', {'fields': [{'field_id': 'declared_total', 'value': '1'}]}, ui);
    expect((r.response['results'] as List).first['status'], 'rejected');
    expect(needed(s).any((f) => f.id == 'tax_year' || f.id == 'decl_pan'), false, reason: 'auto fields are never asked');
  });

  test('PAN is typed and checked; a copy goes into the declaration', () {
    final f121 = form('form-121');
    final pan = f121.fields.firstWhere((f) => f.id == 'pan');
    expect(inputMethod(pan), 'type');
    expect(validateAnswer(pan, 'abcde1234f').value, 'ABCDE1234F');
    expect(validateAnswer(pan, 'ABCD1234F').ok, false);
    final s = Session([]);
    openFormIn(s, f121);
    final c = checkValue(s, pan, 'ABCDE1234F', typed: true);
    setAnswer(s, pan, c.value, typed: true);
    expect(s.answers['decl_pan'], 'ABCDE1234F');
  });

  test("the nominee's age comes from their date of birth", () async {
    final s = Session([])..heard.add('nominee ki janam tithi 15 March 1990');
    openFormIn(s, form('nomination-da1'));
    await execTool(s, 'set_fields', {'fields': [{'field_id': 'nominee_dob', 'value': '15/03/1990'}]}, NoUi());
    expect(s.answers['nominee_age'], '${ageFromDob('15/03/1990')}');
  });

  test('the existing forms still work out the same values', () {
    final au = FormDef.fromJson(jsonDecode(File('assets/forms/au-withdrawal-slip.json').readAsStringSync()) as Map);
    final s = Session([]);
    openFormIn(s, au);
    expect(s.answers['date'], todayDdMmYyyy());
    final amount = au.fields.firstWhere((f) => f.id == 'amount');
    setAnswer(s, amount, '2500');
    expect(s.answers['amount_words'], 'TWO THOUSAND FIVE HUNDRED RUPEES');
  });
}

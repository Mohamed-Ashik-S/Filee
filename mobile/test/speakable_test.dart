import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/models.dart';
import 'package:fillyyy/say.dart';

void main() {
  test('Rs and ₹ are read as rupees', () {
    expect(speakable('Amount (Rs.): fifteen thousand rupees'), 'Amount in rupees: fifteen thousand rupees');
    expect(speakable('Please check Rs. 15000'), 'Please check 15000 rupees');
    expect(speakable('₹500 only'), '500 rupees only');
    expect(speakable('राशि (Rs.): 15,000 रुपये'), 'राशि (रुपये में): 15,000 रुपये');
    expect(speakable('Mrs Sharma, Rsvp'), 'Mrs Sharma, Rsvp');
  });

  test('a value is read back as a sentence with a plain field name', () {
    final dob = FieldDef.fromJson({'id': 'dob', 'type': 'date', 'label': {'en': 'Date of Birth (day/month/year)', 'hi': 'जन्म तिथि (दिन/माह/वर्ष)'}});
    expect(spokenSentence(dob, '19/10/2003', 'en'), 'Your date of birth is 19 October 2003.');
    expect(speakable('What is your Mobile No.?'), 'What is your Mobile number?');
  });
}

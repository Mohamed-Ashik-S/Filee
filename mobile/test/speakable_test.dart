import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/say.dart';

void main() {
  test('Rs and ₹ are read as rupees', () {
    expect(speakable('Amount (Rs.): fifteen thousand rupees'), 'Amount in rupees: fifteen thousand rupees');
    expect(speakable('Please check Rs. 15000'), 'Please check 15000 rupees');
    expect(speakable('₹500 only'), '500 rupees only');
    expect(speakable('राशि (Rs.): 15,000 रुपये'), 'राशि (रुपये में): 15,000 रुपये');
    expect(speakable('Mrs Sharma, Rsvp'), 'Mrs Sharma, Rsvp');
  });
}

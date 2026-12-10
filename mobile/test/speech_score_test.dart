import 'package:filee/lab/speech_score.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SpeechSentence byId(String id) => speechSentences.firstWhere((s) => s.id == id);

  test('normalizes numbers, Devanagari digits, nukta and punctuation', () {
    expect(normalizeSpeech('My phone is 98401 23456.'), 'my phone is 9840123456');
    expect(normalizeSpeech('₹25,000'), '25000');
    expect(normalizeSpeech('२५०००'), '25000');
    expect(normalizeSpeech('हज़ार हाँ'), 'हजार हां');
  });

  test('word error rate', () {
    expect(wordErrorRate('my branch is mangam', 'My branch is Mangam.'), 0);
    expect(wordErrorRate('my branch is mangam', 'my branch is among'), 0.25);
    expect(wordErrorRate('a b', ''), 1);
  });

  test('keywords decide the pass', () {
    expect(scoreSpeech(byId('en-withdraw'), 'I want to withdraw ₹25,000').pass, isTrue);
    expect(scoreSpeech(byId('en-branch'), 'my branch is among').missing, ['mangam']);
    expect(scoreSpeech(byId('hinglish-25000'), 'मुझे 25000 रुपए निकालने हैं').pass, isTrue);
    expect(scoreSpeech(byId('hinglish-name'), 'मेरा नाम राजेश कुमार है').wer, 0);
    expect(scoreSpeech(byId('hinglish-account'), 'mera account number 1234 5678 9012 hai').pass, isTrue);
  });
}

import 'package:claim_saathi/core/config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => AppLang.current = AppLang.options.first); // English

  test('a Telugu sentence switches to Telugu', () {
    expect(AppLang.fromSpeech('te-IN', 'మా అమ్మ హాస్పిటల్లో అడ్మిట్ అయింది')?.code, 'te-IN');
  });

  test('Kannada and Malayalam switch too', () {
    expect(AppLang.fromSpeech('kn-IN', 'ನನ್ನ ತಾಯಿ ಆಸ್ಪತ್ರೆಗೆ ದಾಖಲಾಗಿದ್ದಾರೆ, ನಾನು ಏನು')?.code, 'kn-IN');
    expect(AppLang.fromSpeech('ml-IN', 'എന്റെ അമ്മ ആശുപത്രിയിൽ അഡ്മിറ്റ് ആണ്')?.code, 'ml-IN');
  });

  test('one-word replies never switch', () {
    expect(AppLang.fromSpeech('kn-IN', 'ಅವನು'), isNull);
  });

  test('same language: no switch', () {
    AppLang.current = AppLang.options.firstWhere((l) => l.code == 'te-IN');
    expect(AppLang.fromSpeech('te-IN', 'నా పాలసీలో రూమ్ రెంట్ ఎంత'), isNull);
  });

  test('detected English but Telugu script: Telugu wins', () {
    expect(AppLang.fromSpeech('en-IN', 'నా policy లో room rent ఎంత')?.code, 'te-IN');
  });

  test('English sentence from Telugu switches to English', () {
    AppLang.current = AppLang.options.firstWhere((l) => l.code == 'te-IN');
    expect(AppLang.fromSpeech('en-IN', 'My mother is admitted in the hospital')?.code, 'en-IN');
  });
}

/// App configuration.
///
/// Values come from `--dart-define-from-file=.env` at build time (see README).
/// `.env` is git-ignored: never commit keys, the repo is public.
library;

import '../services/translator.dart';

class AppInfo {
  /// Product name in one place, so a rename is a one-line change.
  static const name = 'Claim Saathi';
}

class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Public anon key (safe in the app; data is protected by Row Level Security).
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Optional. Enables Sarvam's realtime streaming STT straight from the app.
  /// Leave EMPTY to keep the key server-side: the app then uses the `stt`
  /// edge function (a little slower, but nothing secret ships in the app).
  static const sarvamKey = String.fromEnvironment('SARVAM_API_KEY');

  static bool get backendConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}

/// The ONE language the family picks in the dropdown: the screen shows it,
/// Saathi listens in it and speaks it. All languages Sarvam supports.
/// English, Telugu and Hindi screen text is built in; the others are
/// translated on the fly by the `translate` function (see Translator).
class AppLang {
  const AppLang(this.label, this.code, this.english);
  final String label; // native name shown in the dropdown
  final String code; // BCP-47 for Sarvam
  final String english; // English name, shown under the native one

  static const options = [
    AppLang('English', 'en-IN', 'English'),
    AppLang('हिंदी', 'hi-IN', 'Hindi'),
    AppLang('తెలుగు', 'te-IN', 'Telugu'),
    AppLang('தமிழ்', 'ta-IN', 'Tamil'),
    AppLang('ಕನ್ನಡ', 'kn-IN', 'Kannada'),
    AppLang('മലയാളം', 'ml-IN', 'Malayalam'),
    AppLang('मराठी', 'mr-IN', 'Marathi'),
    AppLang('ગુજરાતી', 'gu-IN', 'Gujarati'),
    AppLang('বাংলা', 'bn-IN', 'Bengali'),
    AppLang('ਪੰਜਾਬੀ', 'pa-IN', 'Punjabi'),
    AppLang('ଓଡ଼ିଆ', 'od-IN', 'Odia'),
  ];

  static AppLang current = options.first;

  /// The language to switch to after the family spoke, or null to keep the
  /// current one. Sarvam's detection is used for real sentences (3+ words);
  /// if it says English but the words are in an Indian script, the script
  /// wins (code-mixed speech).
  static AppLang? fromSpeech(String? detected, String transcript) {
    final words = transcript.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    if (words < 3) return null;
    var code = detected ?? '';
    if (code.isEmpty || code == 'unknown' || code == 'en-IN') {
      code = _scriptLang(transcript) ?? code;
    }
    for (final l in options) {
      if (l.code == code) return l.code == current.code ? null : l;
    }
    return null;
  }

  /// Language from the script of the words (Devanagari → Hindi).
  static String? _scriptLang(String t) {
    const ranges = [
      (0x0900, 0x097F, 'hi-IN'), (0x0980, 0x09FF, 'bn-IN'), (0x0A00, 0x0A7F, 'pa-IN'),
      (0x0A80, 0x0AFF, 'gu-IN'), (0x0B00, 0x0B7F, 'od-IN'), (0x0B80, 0x0BFF, 'ta-IN'),
      (0x0C00, 0x0C7F, 'te-IN'), (0x0C80, 0x0CFF, 'kn-IN'), (0x0D00, 0x0D7F, 'ml-IN'),
    ];
    final counts = <String, int>{};
    for (final r in t.runes) {
      for (final (lo, hi, code) in ranges) {
        if (r >= lo && r <= hi) counts[code] = (counts[code] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return null;
    return (counts.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
  }
}


/// Every line a family reads or hears, in Telugu / Hindi / English.
/// Other languages are AI-translated on the fly (Translator).
/// Kept short on purpose: Saathi speaks, the screen only confirms.
class T {
  static String get _c => AppLang.current.code;
  static String _p(String te, String hi, String en) => switch (_c) {
        'te-IN' => te,
        'hi-IN' => hi,
        'en-IN' => en,
        _ => Translator.i.get(_c, en), // other languages: AI-translated, cached
      };

  // ── Voice + dock ─────────────────────────────────────────────────────────
  static String get tapToTalk => _p('నొక్కి మాట్లాడండి', 'दबाकर बोलिए', 'Tap and talk');
  static String get listening => _p('వింటున్నాను… పంపడానికి నొక్కండి', 'सुन रही हूँ… भेजने के लिए दबाएँ', 'Listening… tap to send');
  static String get micPermission => _p('మైక్ అనుమతి ఇవ్వండి, లేదా టైప్ చేయండి.', 'माइक की अनुमति दीजिए, या टाइप कीजिए.', 'Please allow the microphone, or type instead.');
  static String get thinking => _p('ఆలోచిస్తున్నాను…', 'सोच रही हूँ…', 'Thinking…');
  static String get speaking => _p('చెబుతున్నాను… ఆపడానికి నొక్కండి', 'बोल रही हूँ… रोकने को दबाइए', 'Speaking… tap to stop');
  static String get listen => _p('వినండి', 'सुनें', 'Listen');
  static String get stop => _p('ఆపు', 'रोकें', 'Stop');

  // ── Insurances view (inside the main screen, no pop-ups) ─────────────────
  static String get insurances => _p('ఇన్సూరెన్స్ ప్లాన్లు', 'बीमा प्लान', 'Insurance plans');
  static String get back => _p('వెనక్కి', 'वापस', 'Back');
  static String get suggested => _p('మీకు సూచన', 'आपके लिए सुझाव', 'SUGGESTED FOR YOU');
  static String get suggestHint => _p(
      'మీ ఇంట్లో ఎవరెవరు ఉన్నారు, వయసు ఎంత అని చెప్పండి. ఏది సరిపోతుందో సూచిస్తాను.',
      'घर में कौन-कौन है और उम्र कितनी है, बताइए। मैं सुझाऊँगी कौन सा सही है।',
      "Tell me who is in your family and their ages. I'll suggest the right one.");
  static String get choose => _p('ఈ ప్లాన్ తీసుకుంటాను', 'यह प्लान लूँगा', 'Choose this plan');
  static String confirmBuy(String plan, String price) =>
      _p('$plan తీసుకోవాలా? $price', '$plan लेना है? $price', 'Take $plan for $price?');
  static String get demoNoPayment => _p('డెమో: డబ్బు తీసుకోము', 'डेमो: कोई पैसा नहीं लिया जाएगा', 'Demo: no money is taken');
  static String get iHaveThis => _p('ఇది నా దగ్గర ఉంది', 'यह मेरे पास है', 'I already have this');
  static List<String> get startedAgo => [
        _p('ఈ నెల', 'इस महीने', 'This month'),
        _p('1 సం. లోపు', '1 साल से कम', 'Under 1 yr'),
        _p('1–2 సం.', '1–2 साल', '1–2 yrs'),
        _p('2–3 సం.', '2–3 साल', '2–3 yrs'),
        _p('3+ సం.', '3+ साल', '3+ yrs'),
      ];
  static String get whatWouldPay => _p('ఎంత చెల్లిస్తుంది?', 'कितना देगा?', 'What would it pay?');
  /// Dock button: show hospital papers (bill, discharge, pharmacy) to Saathi.
  static String get show => _p('బిల్లులు', 'बिल', 'Bills');
  static String get type => _p('టైప్', 'टाइप', 'Type');
  static String get typeHint => _p('ఏదైనా అడగండి…', 'कुछ भी पूछिए…', 'Ask anything…');
  static String get language => _p('భాష', 'भाषा', 'Language');
  static String get talkPerson => _p('మనిషితో మాట్లాడండి', 'इंसान से बात करें', 'Talk to a person');
  static String get personBody => _p(
      'పైలట్‌లో ఇది శిక్షణ పొందిన సహాయకుడికి కలుపుతుంది. ఈ డెమోలో ఇది పని చేయదు.',
      'पायलट में यह एक प्रशिक्षित सहायक से जोड़ेगा। इस डेमो में यह चालू नहीं है।',
      'In the pilot this connects you to a trained helper. It is not active in this demo.');
  static String get ok => _p('సరే', 'ठीक है', 'OK');

  // ── Home ─────────────────────────────────────────────────────────────────
  static String get hello => _p('నమస్తే! నేను సాథీ.', 'नमस्ते! मैं साथी हूँ।', "Namaste! I'm Saathi.");
  static String get helloSub => _p(
      'హెల్త్ ఇన్సూరెన్స్ గురించి ఏదైనా అడగండి — లేదా ఏదైనా పేపర్ చూపించండి.',
      'हेल्थ इंश्योरेंस के बारे में कुछ भी पूछिए — या कोई कागज़ दिखाइए।',
      'Ask me anything about health insurance — or show me a paper.');
  static String get trySaying => _p('ఇలా అడగండి', 'ऐसे पूछिए', 'TRY SAYING');
  static String get sugPlan => _p('నా కుటుంబానికి ఏ ప్లాన్ సరైనది?', 'मेरे परिवार के लिए कौन सा प्लान सही है?', 'Which plan is right for my family?');
  static String get sugFather => _p('మా నాన్న అడ్మిట్ అయితే ఎంత వస్తుంది?', 'पिताजी भर्ती हुए तो कितना मिलेगा?', "If my father is admitted, what's paid?");
  static String get sugMine => _p('నా పాలసీ చెప్పు', 'मेरी पॉलिसी समझाओ', 'Explain my policy');
  static String get sugHospital => _p('మేము హాస్పిటల్‌లో ఉన్నాం', 'हम अस्पताल में हैं', 'We are in the hospital');
  static String get sugBill => _p('నా హాస్పిటల్ బిల్ చెక్ చేయి', 'मेरा अस्पताल बिल जाँचो', 'Check my hospital bill');
  static String get sugStatus => _p('నా క్లెయిమ్ ఎక్కడ ఉంది?', 'मेरा क्लेम कहाँ है?', 'Where is my claim?');
  static String get sugHave => _p('నాకు ఇప్పటికే ఇన్సూరెన్స్ ఉంది', 'मेरे पास पहले से बीमा है', 'I already have insurance');

  // ── The family's own policy ──────────────────────────────────────────────
  static String get whichPolicy => _p(
      'మీ దగ్గర ఏ ఇన్సూరెన్స్ ఉంది? కింద ఎంచుకోండి, బిల్ దాని ప్రకారమే చెక్ చేస్తాను.',
      'आपके पास कौन सा बीमा है? नीचे चुनिए, मैं बिल उसी के हिसाब से जाँचूँगी।',
      'Which insurance do you have? Pick it below and I will check bills against it.');
  static String get pickYourPlan => _p('మీ ప్లాన్ ఎంచుకోండి', 'अपना प्लान चुनिए', 'Pick your plan');
  static String get policyStartQ => _p('పాలసీ ఎప్పుడు మొదలైంది?', 'पॉलिसी कब शुरू हुई?', 'When did the policy start?');
  static String get policyStartWhy => _p(
      'వెయిటింగ్ పీరియడ్ దీని మీదే ఆధారపడుతుంది. పాలసీ కార్డ్ మీద ఉంటుంది.',
      'वेटिंग पीरियड इसी पर निर्भर है। पॉलिसी कार्ड पर लिखा होता है।',
      'Waiting periods depend on this. It is printed on the policy card.');
  static String policySaved(String plan) => _p(
      'సరే, మీ $plan గుర్తుపెట్టుకున్నాను. హాస్పిటల్ బిల్ చూపిస్తే ఎంత వస్తుందో చెబుతాను.',
      'ठीक है, आपका $plan याद रख लिया। अस्पताल का बिल दिखाइए तो बताऊँगी कितना मिलेगा।',
      "Got it, I've saved your $plan. Show me a hospital bill and I'll tell you how much it pays.");
  static String since(String date) => _p('$date నుండి', '$date से', 'since $date');
  static String get changePolicy => _p('మార్చు', 'बदलें', 'Change');
  static String get showedPapers => _p('📷 హాస్పిటల్ పేపర్లు చూపించాను', '📷 अस्पताल के कागज़ दिखाए', '📷 Showed the hospital papers');
  static String showedN(int n) => _p('📷 $n పేపర్లు చూపించాను', '📷 $n कागज़ दिखाए', '📷 Showed $n paper${n == 1 ? '' : 's'}');
  static String get consentAsk => _p(
      'మీ హాస్పిటల్ పేపర్లు ఈ క్లెయిమ్ చెక్ కోసం మాత్రమే చదువుతాను, ఎక్కడా దాచను. సరేనా?',
      'मैं आपके अस्पताल के कागज़ सिर्फ़ इस क्लेम की जाँच के लिए पढ़ूँगी, कहीं सेव नहीं करूँगी। ठीक है?',
      "I'll read your hospital papers only to check this claim, and I won't keep them. Is that OK?");
  static String get consentYes => _p('సరే, పేపర్లు చూపిస్తాను', 'ठीक है, कागज़ दिखाता हूँ', 'OK, show my papers');
  static String get readingPapers => _p('మీ పేపర్లు చదువుతున్నాను…', 'आपके कागज़ पढ़ रही हूँ…', 'Reading your papers…');
  static String get noBillFound => _p(
      'ఈ ఫోటోలలో హాస్పిటల్ బిల్ కనిపించలేదు. బిల్ ఫోటో కూడా చూపించండి.',
      'इन फोटो में अस्पताल का बिल नहीं मिला। बिल की फोटो भी दिखाइए।',
      "I couldn't find the hospital bill in these photos. Please show the bill too.");
  static String get stillNeeded => _p('ఇంకా కావాలి', 'अभी चाहिए', 'STILL NEEDED');
  static String paperName(String type) => switch (type) {
        'hospital_bill' => _p('హాస్పిటల్ బిల్', 'अस्पताल का बिल', 'Hospital bill'),
        'discharge_summary' => _p('డిశ్చార్జ్ సమ్మరీ', 'डिस्चार्ज समरी', 'Discharge summary'),
        'pharmacy_bill' => _p('ఫార్మసీ బిల్లులు', 'फार्मेसी बिल', 'Pharmacy bills'),
        _ => type,
      };
  static String sendTo(String insurer) => _p('ఈ క్లెయిమ్ $insurer కి పంపాలా?', 'यह क्लेम $insurer को भेजना है?', 'Send this claim to $insurer?');
  static String get submittedLine => _p('క్లెయిమ్ పంపబడింది', 'क्लेम भेज दिया गया', 'Claim sent');
  // ── Profile + home status ────────────────────────────────────────────────
  static String get profile => _p('ప్రొఫైల్', 'प्रोफ़ाइल', 'Profile');
  static String get yourFamily => _p('మీ కుటుంబం', 'आपका परिवार', 'Your family');
  static String get autoLangNote => _p(
      'మీరు వేరే భాషలో మాట్లాడితే సాథీ ఆ భాషలోకి మారుతుంది.',
      'आप दूसरी भाषा में बोलें तो साथी उसी भाषा में बदल जाती है।',
      'Speak another language and Saathi switches to it.');
  static String get insurance => _p('ఇన్సూరెన్స్', 'बीमा', 'Insurance');
  static String get insuranceActive => _p('ఇన్సూరెన్స్ యాక్టివ్', 'बीमा चालू', 'Insurance active');
  static String get noCoverYet => _p('ఇంకా హెల్త్ కవర్ లేదు', 'अभी कोई हेल्थ कवर नहीं', 'No health cover yet');
  static String get noCoverSub => _p(
      'మీ కుటుంబానికి ఏ ప్లాన్ సరిపోతుందో సాథీని అడగండి.',
      'साथी से पूछिए कि आपके परिवार के लिए कौन सा प्लान सही है।',
      'Ask Saathi which plan suits your family.');
  static String get yourCover => _p('మీ కవర్', 'आपका कवर', 'YOUR COVER');
  static String get seePlans => _p('ప్లాన్లు చూడండి', 'प्लान देखें', 'See plans');
  static String get otherPlan => _p('వేరే ప్లాన్ ఎంచుకోండి', 'दूसरा प्लान चुनें', 'Choose another plan');
  static String get uploadMyPolicy => _p('మీ పాలసీ అప్‌లోడ్ చేయండి', 'अपनी पॉलिसी अपलोड करें', 'Upload your policy');
  static String get readingPolicy => _p('మీ పాలసీ చదువుతున్నాను…', 'आपकी पॉलिसी पढ़ रही हूँ…', 'Reading your policy…');
  static String get couldNotReadPolicy => _p(
      'పాలసీ చదవలేకపోయాను. స్పష్టమైన ఫోటో తీసి మళ్ళీ ప్రయత్నించండి.',
      'पॉलिसी साफ़ नहीं पढ़ी गई। साफ़ फोटो लेकर फिर कोशिश करें।',
      'Could not read that policy. Please upload a clearer photo.');
  static String get policyUploadPrivacy => _p(
      'మీ పాలసీ నియమాలు తీయడానికి మాత్రమే చదువుతాం. ఫోటోలు సేవ్ చేయము.',
      'सिर्फ़ पॉलिसी नियम निकालने के लिए पढ़ेंगे। फोटो सेव नहीं होतीं।',
      'Read only to extract your policy limits. Photos are not saved.');
  static String policyUploaded(String plan) => _p(
      '$plan సేవ్ అయింది! ఇప్పుడు బిల్ చెక్ లేదా ప్రశ్న అడగండి.',
      '$plan सेव हो गई! अब बिल जाँचें या सवाल पूछें।',
      '$plan saved! Now check a bill or ask any question.');
  static String get chatPrivacy => _p('మాటలు & ప్రైవసీ', 'बातें और प्राइवेसी', 'Chat & privacy');
  static String get photosNeverSaved => _p(
      'బిల్ ఫోటోలు ఎప్పుడూ ఫోన్‌లో దాచము. మాటలు ఈ ఫోన్‌లోనే ఉంటాయి.',
      'बिल की फोटो कभी सेव नहीं होतीं। बातें सिर्फ़ इसी फ़ोन पर रहती हैं।',
      'Bill photos are never saved. Chat stays only on this phone.');
  static String get help => _p('సహాయం', 'मदद', 'Help');
  static String get demo => _p('డెమో', 'डेमो', 'Demo');
  static String get freshStart => _p(
      'కొత్తగా మొదలుపెట్టండి (మాటలు, బిల్, క్లెయిమ్ తొలగించు)',
      'नई शुरुआत करें (बातें, बिल, क्लेम मिटाएँ)',
      'Fresh start (clear chat, bill, claim)');
  static String get addAnotherPhoto => _p('ఇంకో ఫోటో తీయండి', 'एक और फोटो लें', 'Take another');
  static String get prototypeNote => _p(
      'ప్రోటోటైప్ · శాంపిల్ ప్లాన్లు · ఇన్సూరర్ సిమ్యులేట్',
      'प्रोटोटाइप · सैंपल प्लान · इंश्योरर सिम्युलेटेड',
      'Prototype · sample plans · insurer simulated');
  static String billLine(String paid, String billed) =>
      _p('బిల్ చెక్: $billed లో $paid రావచ్చు', 'बिल चेक: $billed में से $paid मिल सकता है', 'Bill check: $paid likely of $billed');
  static String missingN(int n) => _p('$n పేపర్ ఇంకా కావాలి', '$n कागज़ अभी चाहिए', '$n paper${n == 1 ? '' : 's'} still needed');
  static String get sugWhyLess => _p('ఎందుకు తక్కువ వస్తుంది?', 'कम क्यों मिलेगा?', 'Why will I get less?');
  static String get sugMorePapers => _p('ఇంకా పేపర్లు చూపిస్తాను', 'और कागज़ दिखाता हूँ', 'Show more papers');
  static String get sugMotherAdmitted => _p(
      'మా అమ్మ అడ్మిట్ అయింది, ఏం చేయాలి?', 'माँ भर्ती हैं, क्या करना है?', 'Mother is admitted, what do I do?');
  static String get whatNext => _p('చెప్పండి, ఏం కావాలి? కింద ఒకటి ఎంచుకోవచ్చు.',
      'बताइए, क्या चाहिए? नीचे से भी चुन सकते हैं।', 'Tell me what you need, or pick one below.');
  // ── Upload card (Saathi asks for the hospital papers) ────────────────────
  static String get papersTitle => _p('హాస్పిటల్ పేపర్లు', 'अस्पताल के कागज़', 'Hospital papers');
  static String get paperBillLine => _p('ఫైనల్ హాస్పిటల్ బిల్ (ఐటమైజ్డ్)', 'फ़ाइनल अस्पताल बिल (आइटम वाला)', 'Final hospital bill (itemised)');
  static String get paperDischargeLine => _p('డాక్టర్ సంతకం ఉన్న డిశ్చార్జ్ సమ్మరీ', 'डॉक्टर के साइन वाली डिस्चार्ज समरी', 'Discharge summary (doctor-signed)');
  static String get paperPharmacyLine => _p('ఫార్మసీ బిల్లులు', 'फ़ार्मेसी के बिल', 'Pharmacy bills');
  static String get papersPickAll => _p(
      'అన్ని ఫోటోలు ఒకేసారి ఎంచుకోండి, ఏ వరుసలో అయినా. ఏది ఏంటో సాథీ చూసుకుంటుంది.',
      'सारी फोटो एक साथ चुनें, किसी भी क्रम में। कौन सा क्या है, साथी पहचान लेगी।',
      'Pick all photos at once, in any order. Saathi works out which is which.');
  static String get papersPrivacy => _p(
      'మీ క్లెయిమ్ చెక్ కోసం మాత్రమే చదువుతాం. ఫోటోలు సేవ్ చేయము.',
      'सिर्फ़ आपका क्लेम जाँचने के लिए पढ़ेंगे। फोटो सेव नहीं होतीं।',
      'Read only to check your claim. Photos are not saved.');
  static String get uploadPhotos => _p('ఫోటోలు అప్‌లోడ్ చేయండి', 'फोटो अपलोड करें', 'Upload photos');
  static String get uploadMore => _p('ఇంకా అప్‌లోడ్ చేయండి', 'और अपलोड करें', 'Upload more');
  static String get papersChecked => _p('చెక్ అయింది', 'जाँच हो गई', 'Checked');
  static String get uploadAsk => _p(
      'మీ హాస్పిటల్ పేపర్ల ఫోటోలు అప్‌లోడ్ చేయండి. ఎంత వస్తుందో, ఏం కట్ అవుతుందో చెప్తాను.',
      'अपने अस्पताल के कागज़ों की फोटो अपलोड करें। कितना मिलेगा और क्या कटेगा, मैं बताऊँगी।',
      'Upload photos of your hospital papers. I will tell you how much will be paid and what gets cut.');
  static String get askSaathi => _p('సాథీని అడగండి…', 'साथी से पूछिए…', 'Ask Saathi…');
  static String earlier(int n) => _p('ముందు మాటలు ($n)', 'पहले की बातें ($n)', 'Earlier ($n)');
  static String get hideEarlier => _p('దాచు', 'छिपाएँ', 'Hide earlier');
  static String get clearHistory => _p('మాటలన్నీ తొలగించు', 'सारी बातें मिटाएँ', 'Clear history');
  static String get newChat => _p('కొత్త సంభాషణ', 'नई बातचीत', 'New chat');
  static String get pastChats => _p('పాత మాటలు', 'पुरानी बातें', 'Past chats');
  static String get noPastChats => _p('ఇంకా పాత మాటలు లేవు.', 'अभी कोई पुरानी बात नहीं है।', 'No past chats yet.');
  static String turnsCount(int n) => _p('$n సందేశాలు', '$n संदेश', '$n turn${n == 1 ? '' : 's'}');
  static String get clearConfirm => _p('ఈ ఫోన్ నుండి అన్ని మాటలు తొలగించాలా?', 'इस फ़ोन से सारी बातें मिटानी हैं?', 'Delete all past chat from this phone?');
  static String get clearYes => _p('తొలగించు', 'मिटाएँ', 'Delete');
  static String get billCheck => _p('మీ బిల్ చెక్', 'आपका बिल चेक', 'YOUR BILL CHECK');
  static String get seeDetails => _p('పూర్తి వివరాలు, క్లెయిమ్', 'पूरी जानकारी, क्लेम', 'Details & claim');
  static String get trust => _p(
      'సాథీ దారి చూపిస్తుంది · నిర్ణయం ఇన్సూరర్‌ది · మీ అనుమతితోనే పేపర్లు',
      'साथी राह दिखाती है · फ़ैसला इंश्योरर का · कागज़ सिर्फ़ आपकी अनुमति से',
      'Saathi guides · the insurer decides · papers used only with your OK');
  static String activePolicy(String plan) => _p('$plan · యాక్టివ్', '$plan · चालू', '$plan · active');
  static String get eCard => _p('ఈ-కార్డ్', 'ई-कार्ड', 'e-card');
  static String get eCardBody => _p('హాస్పిటల్ డెస్క్ దగ్గర ఇది చూపించండి.', 'अस्पताल डेस्क पर यह दिखाइए।', 'Show this at the hospital desk.');
  static String get policyNo => _p('పాలసీ నం.', 'पॉलिसी नं.', 'Policy no.');
  static String get noPolicyYet => _p(
      'మీకు ఇంకా పాలసీ లేదు. మీ కుటుంబం గురించి చెప్పండి, సరైన ప్లాన్ చూపిస్తాను.',
      'आपके पास अभी पॉलिसी नहीं है। अपने परिवार के बारे में बताइए, मैं सही प्लान दिखाऊँगी।',
      "You don't have a policy yet. Tell me about your family and I'll show the right plan.");
  static String get didntCatch => _p('క్షమించండి, సరిగ్గా వినపడలేదు. మళ్ళీ చెప్పండి.',
      'माफ़ कीजिए, ठीक से सुनाई नहीं दिया। फिर से कहिए।', "Sorry, I didn't catch that. Please say it again.");
  /// The app was built without its keys (.env). Only a developer sees this.
  static String get notSetUp => _p('యాప్ సెటప్ పూర్తి కాలేదు (.env లేదు).',
      'ऐप सेटअप पूरा नहीं है (.env नहीं है)।', 'App not set up: built without .env keys.');
  /// The brain didn't answer (server error / timeout). Not "no internet".
  static String get brainError => _p('క్షమించండి, ఇప్పుడు జవాబు రాలేదు. మళ్ళీ అడగండి.',
      'माफ़ कीजिए, अभी जवाब नहीं मिला। फिर से पूछिए।', "Sorry, I couldn't get an answer just now. Please ask again.");
  static String get plansIntro => _p(
      'ఇవి భాగస్వామ్య ఇన్సూరర్ల ప్లాన్లు. ఒకటి నొక్కితే అది నిజంగా ఎంత చెల్లిస్తుందో చూపిస్తాను.',
      'ये पार्टनर बीमा कंपनियों के प्लान हैं। किसी पर दबाइए, मैं दिखाऊँगी वह असल में कितना देता है।',
      'Here are plans from our partner insurers. Tap one and I will show what it really pays.');
  static String get noRoomCap => _p('పరిమితి లేదు', 'कोई लिमिट नहीं', 'No limit');
  static String get filterAll => _p('అన్నీ', 'सभी', 'All');
  static String get filterFamily => _p('కుటుంబం', 'परिवार', 'Family');
  static String get filterSenior => _p('సీనియర్', 'सीनियर', 'Senior');
  static String get filterBudget => _p('బడ్జెట్', 'बजट', 'Budget');
  static String get filterNoCap => _p('రూమ్ లిమిట్ లేదు', 'नो रूम लिमिट', 'No room cap');

  // ── Plan + payout cards ──────────────────────────────────────────────────
  static String get cost => _p('ఖర్చు', 'कीमत', 'Cost');
  static String get cover => _p('కవర్', 'कवर', 'Cover');
  static String get roomDay => _p('గది / రోజు', 'कमरा / दिन', 'Room / day');
  static String get perYear => _p('/సం.', '/साल', '/yr');
  static String get coPay => _p('కో-పే', 'को-पे', 'Co-pay');
  static String coPayNote(int pct) => _p('మీరు $pct% కో-పే కడతారు', 'आप $pct% को-पे देंगे', 'You pay $pct% co-pay');
  static String get whatItPays => _p('ఎంత చెల్లిస్తుంది · ఉదాహరణ', 'कितना देगा · उदाहरण', 'WHAT IT WOULD PAY · EXAMPLE');
  static String get scDengue => _p('డెంగ్యూ', 'डेंगू', 'Dengue');
  static String get scHeart => _p('హార్ట్ స్టెంట్', 'हार्ट स्टेंट', 'Heart stent');
  static String get scCataract => _p('క్యాటరాక్ట్', 'मोतियाबिंद', 'Cataract');
  static String stayLine(String illness, int days, String bill) => _p(
      '$illness కోసం $days రోజులు అడ్మిట్ · బిల్ $bill',
      '$illness के लिए $days दिन भर्ती · बिल $bill',
      'Admitted $days day${days == 1 ? '' : 's'} for $illness · bill $bill');
  static String get planPays => _p('ప్లాన్ చెల్లిస్తుంది', 'प्लान देगा', 'Plan pays');
  static String get youPay => _p('మీరు కడతారు', 'आप देंगे', 'You pay');
  static String cutRoom(String limit, String amt) => _p(
      'గది $limit/రోజు కంటే ఎక్కువ — మిగతా ఖర్చులూ తగ్గుతాయి: $amt',
      'कमरा $limit/दिन से महँगा — बाकी खर्च भी कटते हैं: $amt',
      'Room above $limit/day — other charges cut too: $amt');
  static String cutNonMed(String amt) => _p('భోజనం, గ్లోవ్స్, కిట్లు కవర్ కావు: $amt',
      'खाना, दस्ताने, किट कवर नहीं: $amt', 'Food, gloves and kits are not covered: $amt');
  static String cutCoPay(int pct, String amt) => _p('$pct% కో-పే: $amt', '$pct% को-पे: $amt', '$pct% co-pay: $amt');
  static String cutCap(String cover, String amt) => _p('$cover కవర్ కంటే ఎక్కువ: $amt',
      '$cover कवर से ज़्यादा: $amt', 'Above your $cover cover: $amt');
  static String waitNote(int years) => _p(
      'ఇది పాలసీ తీసుకున్న $years సంవత్సరాల తర్వాతే చెల్లిస్తారు.',
      'यह पॉलिसी के $years साल बाद ही मिलता है।',
      'Paid only after $years year${years == 1 ? '' : 's'} of the policy.');
  static String get roomTip => _p('రోజుకు లిమిట్ లోపు గది తీసుకుంటే ఇంకేమీ కట్ కాదు.',
      'लिमिट के अंदर कमरा लें तो और कुछ नहीं कटेगा।', 'Pick a room within the daily limit and nothing else is cut.');
  static String get noRoomCapTip => _p('ఈ ప్లాన్‌లో గది అద్దె పరిమితి లేదు.',
      'इस प्लान में कमरे के किराए की कोई लिमिट नहीं है।', 'This plan has no daily room-rent limit.');
  static String payoutSay(String plan, String illness, String bill, String pays, String you) => _p(
      '$plan తో, $illness కి $bill బిల్ అయితే ప్లాన్ $pays చెల్లిస్తుంది, మీరు $you కడతారు.',
      '$plan के साथ, $illness का बिल $bill हो तो प्लान $pays देगा और आप $you देंगे।',
      'With $plan, for a $illness bill of $bill, the plan pays $pays and you pay $you.');
  static String buyPlan(String plan, String price) => _p('$plan కొనండి · $price', '$plan खरीदें · $price', 'Buy $plan · $price');
  static String get buyTitle => _p('కొనే ముందు ఒకసారి చూడండి', 'खरीदने से पहले एक बार देखें', 'Check once before you buy');
  static String get buyBody => _p('ఇది డెమో. డబ్బులు కట్ కావు.', 'यह डेमो है। कोई पैसा नहीं कटेगा।', 'This is a demo. No money is taken.');
  static String get confirm => _p('సరే, కొనండి', 'हाँ, खरीदें', 'Yes, buy');
  static String get cancel => _p('వద్దు', 'रहने दें', 'Cancel');
  static String bought(String plan) => _p(
      'అయిపోయింది! $plan యాక్టివ్. హాస్పిటల్ అవసరమైతే నాకు చెప్పండి, నేను తోడుంటాను.',
      'हो गया! $plan चालू है। अस्पताल जाना पड़े तो मुझे बताइए, मैं साथ रहूँगी।',
      'Done! $plan is active. If you ever go to hospital, tell me — I will be with you.');
  static String get owned => _p('మీ పాలసీ', 'आपकी पॉलिसी', 'YOUR POLICY');

  // ── Hospital mode ────────────────────────────────────────────────────────
  static String get hospitalMode => _p('హాస్పిటల్ మోడ్', 'अस्पताल मोड', 'HOSPITAL MODE');
  static String stepOf(int n, int total) => _p('స్టెప్ $n / $total', 'स्टेप $n / $total', 'STEP $n OF $total');
  static String get hospitalStart => _p('భయపడకండి, నేను తోడున్నాను. ఒక్కో స్టెప్ చేద్దాం.',
      'घबराइए मत, मैं साथ हूँ। एक-एक कदम चलते हैं।', "Don't worry, I'm with you. One step at a time.");
  static String stepTitle(int i, String roomLimit) => switch (i) {
        0 => _p('హాస్పిటల్ డెస్క్ దగ్గర ఈ-కార్డ్ చూపించి, క్యాష్‌లెస్ అడగండి.',
            'अस्पताल डेस्क पर ई-कार्ड दिखाइए और कैशलेस माँगिए।',
            'Show your e-card at the hospital desk and ask for cashless.'),
        1 => _p('రోజుకు $roomLimit లోపు గది తీసుకోండి. ప్రతి బిల్ దాచండి.',
            'रोज़ $roomLimit तक का कमरा लीजिए। हर बिल संभालिए।',
            'Pick a room up to $roomLimit a day. Keep every bill.'),
        2 => _p('డిశ్చార్జ్ ముందు, డిశ్చార్జ్ సమ్మరీపై డాక్టర్ సంతకం తీసుకోండి.',
            'डिस्चार्ज से पहले डिस्चार्ज समरी पर डॉक्टर के साइन लीजिए।',
            'Before discharge, get the discharge summary signed by the doctor.'),
        3 => _p('ఫైనల్ బిల్ నాకు చూపించండి.', 'फाइनल बिल मुझे दिखाइए।', 'Show me the final bill.'),
        _ => _p('నేను చెప్పినవి సరిచేసి, క్లెయిమ్ సబ్మిట్ చేయండి.',
            'मैंने जो बताया वह ठीक करके क्लेम जमा कीजिए।',
            'Fix what I found, then submit the claim.'),
      };
  static String stepBody(int i) => switch (i) {
        0 => _p('క్యాష్‌లెస్ కాకపోతే, ప్రతి బిల్ దాచండి — తర్వాత క్లెయిమ్ చేద్దాం.',
            'कैशलेस न हो तो हर बिल रखिए — बाद में क्लेम करेंगे।',
            "If they can't do cashless, keep every bill — we'll claim it back."),
        1 => _p('ఖరీదైన గది అయితే మిగతా ఖర్చులూ తగ్గిస్తారు.',
            'महँगे कमरे से बाकी खर्च भी कटते हैं।', 'A costlier room cuts the other charges too.'),
        2 => _p('సంతకం లేకపోతే ఇన్సూరర్ క్లెయిమ్ ఆపేయవచ్చు.',
            'साइन न हो तो इंश्योरर क्लेम रोक सकता है।', 'Without the signature the insurer can hold your claim.'),
        3 => _p('సబ్మిట్ ముందే మీ పాలసీతో చెక్ చేస్తాను.',
            'जमा करने से पहले आपकी पॉलिसी से जाँचूँगी।', "I'll check it against your policy before you submit."),
        _ => _p('తర్వాత స్టేటస్ నేను చెబుతాను.', 'बाद में स्टेटस मैं बताऊँगी।', "I'll tell you the status after."),
      };
  static String get done => _p('అయిపోయింది', 'हो गया', 'Done');
  static String get showBill => _p('బిల్ చూపించు', 'बिल दिखाओ', 'Show the bill');
  static String get seeResult => _p('ఫలితం చూడండి', 'नतीजा देखें', 'See the result');
  static String get sayDone => _p('"అయిపోయింది" అనండి', '"हो गया" बोलिए', 'Say "done"');
  static String get leaveHospital => _p('హాస్పిటల్ మోడ్ ఆపండి', 'अस्पताल मोड बंद करें', 'Leave hospital mode');

  // ── Show papers (scan) ───────────────────────────────────────────────────
  static String get scanTitle => _p('మీ పేపర్లు చూపించండి', 'अपने कागज़ दिखाइए', 'Show me your papers');
  static String checkingAgainst(String plan) => _p('$plan తో చెక్', '$plan से जाँच', 'Checking against $plan');
  static String get slotBill => _p('హాస్పిటల్ బిల్', 'अस्पताल का बिल', 'Hospital bill');
  static String get slotDischarge => _p('డిశ్చార్జ్ సమ్మరీ', 'डिस्चार्ज समरी', 'Discharge summary');
  static String get slotPharmacy => _p('ఫార్మసీ బిల్లులు', 'फार्मेसी बिल', 'Pharmacy bills');
  static String get tapToAdd => _p('ఫోటో తీయడానికి నొక్కండి', 'फोटो लेने के लिए दबाइए', 'Tap to take a photo');
  static String get added => _p('జోడించారు', 'जोड़ा गया', 'Added');
  static String get takePhoto => _p('ఫోటో తీయండి', 'फोटो लें', 'Take photo');
  static String get fromGallery => _p('గ్యాలరీ నుండి', 'गैलरी से', 'Choose from gallery');
  static String get consent => _p(
      'ఈ చెక్ కోసం సాథీ ఈ హెల్త్ పేపర్లు చదవడానికి అంగీకరిస్తున్నాను. అడిగితే తొలగిస్తారు.',
      'इस जाँच के लिए साथी को ये हेल्थ कागज़ पढ़ने की अनुमति देता/देती हूँ। कहने पर हटा दिए जाएँगे।',
      'I agree to let Saathi read these health papers for this check. They are deleted on request.');
  static String get checkBill => _p('నా బిల్ చెక్ చేయండి', 'मेरा बिल जाँचें', 'Check my bill');
  static String get checkingTitle => _p('సాథీ మీ బిల్ చెక్ చేస్తోంది', 'साथी आपका बिल जाँच रही है', 'Saathi is checking your bill');
  static String get stReading => _p('మీ పేపర్లు చదువుతున్నాను…', 'आपके कागज़ पढ़ रही हूँ…', 'Reading your papers…');
  static String stRead(String amt) => _p('బిల్ చదివాను — $amt', 'बिल पढ़ लिया — $amt', 'Read the bill — $amt');
  static String stPlan(String plan) => _p('మీ ప్లాన్‌తో పోల్చాను — $plan', 'आपके प्लान से मिलाया — $plan', 'Matched to your plan — $plan');
  static String get stRoom => _p('గది అద్దె', 'कमरे का किराया', 'Room rent');
  static String get stWaiting => _p('వెయిటింగ్ పీరియడ్', 'वेटिंग पीरियड', 'Waiting period');
  static String get stPapers => _p('క్లెయిమ్‌కు కావలసిన పేపర్లు', 'क्लेम के लिए ज़रूरी कागज़', 'Papers needed for the claim');
  static String get couldNotCheck => _p('చెక్ కాలేదు. ఫోటో స్పష్టంగా తీసి మళ్ళీ ప్రయత్నించండి.',
      'जाँच नहीं हो पाई। साफ़ फोटो लेकर फिर कोशिश करें।', 'Could not check. Take a clear photo and try again.');
  static String get trySample => _p('శాంపిల్ బిల్‌తో చూడండి', 'सैंपल बिल से देखें', 'Try a sample bill');

  // ── Result ───────────────────────────────────────────────────────────────
  static String get beforeSubmit => _p('సబ్మిట్ ముందు', 'जमा करने से पहले', 'Before you submit');
  static String get likelyPaid => _p('రావచ్చు', 'मिल सकता है', 'LIKELY PAID');
  static String ofAmt(String amt) => _p('$amt లో', '$amt में से', 'of $amt');
  static String get fixFirst => _p('సబ్మిట్ ముందు ఇది సరిచేయండి', 'जमा करने से पहले यह ठीक करें', 'FIX THIS BEFORE YOU SUBMIT');
  static String get whyLess => _p('ఎందుకు తక్కువ వస్తుంది', 'कम क्यों मिलेगा', "WHY YOU'LL GET LESS");
  static String get allGood => _p('అన్నీ సరిగ్గా ఉన్నాయి', 'सब ठीक है', 'ALL GOOD');
  static String get showDischarge => _p('డిశ్చార్జ్ సమ్మరీ చూపించు', 'डिस्चार्ज समरी दिखाओ', 'Show discharge summary');
  static String get claimForm => _p('క్లెయిమ్ ఫారం', 'क्लेम फॉर्म', 'Claim form');
  static String get submitClaim => _p('క్లెయిమ్ సబ్మిట్', 'क्लेम जमा करें', 'Submit claim');
  static String get submitBody => _p(
      'డెమో: ఇది శాంపిల్ ఇన్సూరర్‌కు వెళ్తుంది. నిర్ణయం ఇన్సూరర్‌ది.',
      'डेमो: यह सैंपल इंश्योरर को जाएगा। फ़ैसला इंश्योरर का है।',
      'Demo: this goes to the sample insurer. The insurer decides.');
  static String get submitAnyway => _p('అయినా సబ్మిట్ చేయండి', 'फिर भी जमा करें', 'Submit anyway');

  // ── Claim form ───────────────────────────────────────────────────────────
  static String get claimFormCaps => _p('ముందే నింపిన క్లెయిమ్ ఫారం', 'पहले से भरा क्लेम फॉर्म', 'PRE-FILLED CLAIM FORM');
  static String get amountClaimed => _p('క్లెయిమ్ మొత్తం', 'क्लेम राशि', 'Amount claimed');
  static String get docsNeeded => _p('ఇంకా కావలసిన పేపర్లు', 'अभी चाहिए कागज़', 'DOCUMENTS STILL NEEDED');
  static String docsLeft(int n) => _p('$n మిగిలాయి', '$n बाकी', '$n left');

  // ── Claim status (insurer simulated) ─────────────────────────────────────
  static String yourClaim(String amt) => _p('మీ క్లెయిమ్ · $amt', 'आपका क्लेम · $amt', 'YOUR CLAIM · $amt');
  static String get stageSubmitted => _p('మీ క్లెయిమ్ పంపబడింది. ఇన్సూరర్ కొన్ని రోజుల్లో చూస్తారు.',
      'आपका क्लेम भेज दिया गया। इंश्योरर कुछ दिनों में देखेगा।', 'Your claim is sent. The insurer will look at it in a few days.');
  static String get stageReceived => _p('ఇన్సూరర్‌కు మీ క్లెయిమ్ అందింది, చెక్ చేస్తున్నారు.',
      'इंश्योरर को आपका क्लेम मिल गया, जाँच चल रही है।', 'The insurer has your claim and is checking it.');
  static String get stageQuery => _p(
      'ఇన్సూరర్‌కు ఇంకో పేపర్ కావాలి: ఫార్మసీ బిల్లులు. నాకు చూపించండి, నేను పంపుతాను.',
      'इंश्योरर को एक और कागज़ चाहिए: फार्मेसी बिल। मुझे दिखाइए, मैं भेज दूँगी।',
      "The insurer needs one more paper: the pharmacy bills. Show them to me and I'll send them.");
  static String stageApproved(String amt) => _p(
      'మంచి వార్త! ఇన్సూరర్ $amt ఆమోదించారు. కొన్ని రోజుల్లో బ్యాంక్‌కు వస్తుంది.',
      'अच्छी खबर! इंश्योरर ने $amt मंज़ूर किए। कुछ दिनों में बैंक में आएँगे।',
      'Good news! The insurer approved $amt. It reaches your bank in a few days.');
  static String stagePaid(String amt) => _p('$amt మీ బ్యాంక్‌కు జమ అయింది.', '$amt आपके बैंक में आ गए।', '$amt is paid to your bank.');
  static String get tlSubmitted => _p('సబ్మిట్ చేశారు', 'जमा किया', 'Submitted');
  static String get tlReceived => _p('ఇన్సూరర్‌కు అందింది', 'इंश्योरर को मिला', 'Insurer received it');
  static String get tlQuery => _p('ఇన్సూరర్ ఒక ప్రశ్న అడిగారు', 'इंश्योरर ने सवाल पूछा', 'Insurer asked a question');
  static String get tlDecision => _p('నిర్ణయం', 'फ़ैसला', 'Decision');
  static String get tlPaid => _p('బ్యాంక్‌లో డబ్బు', 'बैंक में पैसा', 'Money in your bank');
  static String get youAreHere => _p('మీరు ఇక్కడ ఉన్నారు', 'आप यहाँ हैं', 'you are here');
  static String get showPharmacy => _p('ఫార్మసీ బిల్లులు చూపించు', 'फार्मेसी बिल दिखाओ', 'Show pharmacy bills');
  static String get simulatedNote => _p('డెమో కోసం ఇన్సూరర్ వైపు సిమ్యులేట్ · నిర్ణయం ఇన్సూరర్‌ది',
      'डेमो के लिए इंश्योरर साइड सिम्युलेटेड · फ़ैसला इंश्योरर का', 'Insurer side simulated for the demo · the insurer decides');
}

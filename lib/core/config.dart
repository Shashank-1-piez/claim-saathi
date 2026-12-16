/// App configuration.
///
/// Values come from `--dart-define-from-file=.env` at build time (see README).
/// `.env` is git-ignored: never commit keys, the repo is public.
library;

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

/// The language the family picks up front. One fixed language (instead of
/// auto-detect per turn) keeps transcription of names reliable.
class AppLang {
  const AppLang(this.label, this.code, this.short);
  final String label; // native label shown on the chip
  final String code; // BCP-47 for Sarvam: en-IN / hi-IN / te-IN
  final String short;

  static const options = [
    AppLang('తెలుగు', 'te-IN', 'TE'),
    AppLang('हिंदी', 'hi-IN', 'HI'),
    AppLang('English', 'en-IN', 'EN'),
  ];

  static AppLang current = options.first;
}

/// Every line a family reads or hears, in Telugu / Hindi / English.
/// Kept short on purpose: Saathi speaks, the screen only confirms.
class T {
  static String get _c => AppLang.current.code;
  static String _p(String te, String hi, String en) =>
      _c == 'te-IN' ? te : (_c == 'hi-IN' ? hi : en);

  // Bottom bar
  static String get tabPolicies => _p('పాలసీలు', 'पॉलिसी', 'Policies');
  static String get tabBill => _p('బిల్ చెక్', 'बिल जाँच', 'Bill check');

  // Voice states
  static String get tapToSpeak => _p('నొక్కి మాట్లాడండి', 'दबाकर बोलिए', 'Tap and speak');
  static String get listening => _p('వింటున్నాను…', 'सुन रही हूँ…', 'Listening…');
  static String get thinking => _p('ఆలోచిస్తున్నాను…', 'सोच रही हूँ…', 'Thinking…');
  static String get speaking => _p('చెబుతున్నాను…', 'बोल रही हूँ…', 'Speaking…');
  static String get listen => _p('వినండి', 'सुनें', 'Listen');

  // Policies tab
  static String get policiesTitle => _p('హెల్త్ పాలసీలు', 'हेल्थ पॉलिसी', 'Health policies');
  static String get policiesSub => _p('స్పీకర్ నొక్కండి, సాథీ మీ భాషలో చెబుతుంది',
      'स्पीकर दबाइए, साथी आपकी भाषा में समझाएगी', 'Tap the speaker and Saathi explains');
  static String get yourPolicy => _p('మీ పాలసీ · యాక్టివ్', 'आपकी पॉलिसी · चालू', 'YOUR POLICY · ACTIVE');
  static String get cover => _p('కవర్', 'कवर', 'Cover');
  static String get perYearLabel => _p('సంవత్సరానికి', 'साल का', 'Per year');
  static String get roomRent => _p('గది అద్దె', 'कमरे का किराया', 'Room rent');
  static String get coPay => _p('కో-పే', 'को-पे', 'Co-pay');
  static String get perDay => _p('/రోజు', '/दिन', '/day');
  static String get waitingPeriods => _p('వెయిటింగ్ పీరియడ్', 'वेटिंग पीरियड', 'Waiting periods');
  static String get notCovered => _p('కవర్ కానివి', 'कवर नहीं', 'Not covered');
  static String get details => _p('వివరాలు', 'विवरण', 'Details');
  static String get less => _p('తక్కువ', 'कम', 'Less');
  static String get buySim => _p('కొనండి (డెమో)', 'खरीदें (डेमो)', 'Buy (simulated)');
  static String get buyBody => _p('ఇది డెమో. డబ్బులు కట్ కావు.',
      'यह डेमो है। कोई पैसा नहीं कटेगा।', 'This is a demo. No money is taken.');
  static String get confirm => _p('సరే, కొనండి', 'हाँ, खरीदें', 'Yes, buy');
  static String get bought => _p('అయిపోయింది! మీ పాలసీ యాక్టివ్.',
      'हो गया! आपकी पॉलिसी चालू है।', 'Done! Your policy is active.');
  static String planExplain(String name, String cover, String premium, String room) => _p(
      '$name: $cover వరకు హాస్పిటల్ ఖర్చు కవర్. సంవత్సరానికి $premium. గది అద్దె రోజుకు $room వరకు.',
      '$name: $cover तक अस्पताल का खर्च कवर। साल का $premium। कमरे का किराया रोज़ $room तक।',
      '$name: covers hospital bills up to $cover. $premium a year. Room rent up to $room a day.');
  static String explainAsk(String planName) =>
      'Explain the $planName plan to me simply: what it covers, the room rent limit, '
      'waiting periods and what is not covered.';

  // Saathi voice
  static String get voiceTitle => 'Saathi';
  static String get voiceSub => _p('పాలసీ లేదా బిల్ గురించి ఏదైనా అడగండి',
      'पॉलिसी या बिल के बारे में कुछ भी पूछिए', 'Ask anything about your policy or bill');
  static String get greet => _p(
      'నమస్తే! నేను సాథీ. పాలసీ, హాస్పిటల్, బిల్ — ఏదైనా అడగండి.',
      'नमस्ते! मैं साथी हूँ। पॉलिसी, अस्पताल, बिल — कुछ भी पूछिए।',
      "Namaste! I'm Saathi. Ask me about policies, hospital or your bill.");
  static String get chipExplain => _p('నా పాలసీ చెప్పు', 'मेरी पॉलिसी समझाओ', 'Explain my policy');
  static String get chipHospital => _p('హాస్పిటల్‌లో ఉన్నాం', 'अस्पताल में हैं', 'We are in hospital');
  static String get chipBill => _p('నా బిల్ చెక్ చేయి', 'मेरा बिल जाँचो', 'Check my bill');
  static String get hospitalSteps => _p(
      'భయపడకండి. గది రోజుకు మీ లిమిట్ లోపే తీసుకోండి. ప్రతి ఫార్మసీ బిల్ దాచండి. డిశ్చార్జ్ ముందు సంతకం ఉన్న డిశ్చార్జ్ సమ్మరీ, ఫైనల్ బిల్ తీసుకోండి. తర్వాత బిల్ చెక్‌లో ఫోటో తీయండి.',
      'घबराइए मत। कमरा अपनी रोज़ की लिमिट के अंदर लीजिए। हर फार्मेसी बिल संभालिए। डिस्चार्ज से पहले साइन की हुई डिस्चार्ज समरी और फाइनल बिल लीजिए। फिर बिल जाँच में फोटो लीजिए।',
      "Don't worry. Keep the room within your daily limit. Keep every pharmacy bill. Before discharge, get the signed discharge summary and final bill. Then take photos in Bill check.");
  static String get openBill => _p('బిల్ చెక్ తెరవండి', 'बिल जाँच खोलें', 'Open Bill check');
  static String get noPolicyYet => _p(
      'మీకు ఇంకా పాలసీ లేదు. పాలసీలు ట్యాబ్‌లో చూడండి, లేదా మీ కుటుంబం గురించి చెప్పండి.',
      'आपके पास अभी पॉलिसी नहीं है। पॉलिसी टैब देखिए, या अपने परिवार के बारे में बताइए।',
      "You don't have a policy yet. See the Policies tab, or tell me about your family.");
  static String get didntCatch => _p('క్షమించండి, సరిగ్గా వినపడలేదు. మళ్ళీ చెప్పండి.',
      'माफ़ कीजिए, ठीक से सुनाई नहीं दिया। फिर से कहिए।', "Sorry, I didn't catch that. Please say it again.");
  static String get offline => _p('ఇంటర్నెట్ లేదు. బటన్లు వాడండి.',
      'इंटरनेट नहीं है। बटन इस्तेमाल करें।', 'No connection. Use the buttons.');

  // Bill check
  static String get billTitle => _p('బిల్ చెక్', 'बिल जाँच', 'Bill check');
  static String get billSub => _p('సబ్మిట్ ముందే, ఏది కట్ అవుతుందో తెలుసుకోండి',
      'जमा करने से पहले जानिए क्या कट सकता है', 'Before you submit, find what may get cut');
  static String get checkingAgainst => _p('ఈ పాలసీతో చెక్', 'इस पॉलिसी से जाँच', 'Checking against');
  static String get addPhotos => _p('ఫోటోలు జోడించండి', 'फोटो जोड़ें', 'ADD PHOTOS');
  static String get slotBill => _p('హాస్పిటల్ బిల్', 'अस्पताल का बिल', 'Hospital bill');
  static String get slotDischarge => _p('డిశ్చార్జ్ సమ్మరీ', 'डिस्चार्ज समरी', 'Discharge summary');
  static String get slotPharmacy => _p('ఫార్మసీ, టెస్ట్ బిల్లులు', 'फार्मेसी और टेस्ट बिल', 'Pharmacy and test bills');
  static String get tapToAdd => _p('ఫోటో తీయడానికి నొక్కండి', 'फोटो लेने के लिए दबाइए', 'Tap to take a photo');
  static String get optional => _p('ఐచ్ఛికం', 'ज़रूरी नहीं', 'Optional');
  static String added(int n) => _p('$n పేజీలు జోడించారు', '$n पेज जोड़े', '$n page${n == 1 ? '' : 's'} added');
  static String get takePhoto => _p('ఫోటో తీయండి', 'फोटो लें', 'Take photo');
  static String get fromGallery => _p('గ్యాలరీ నుండి', 'गैलरी से', 'Choose from gallery');
  static String get consent => _p(
      'ఈ చెక్ కోసం సాథీ ఈ హెల్త్ పేపర్లు చదవడానికి అంగీకరిస్తున్నాను. అడిగితే తొలగిస్తారు.',
      'इस जाँच के लिए साथी को ये हेल्थ कागज़ पढ़ने की अनुमति देता/देती हूँ। कहने पर हटा दिए जाएँगे।',
      'I agree to let Saathi read these health papers for this check. They are deleted on request.');
  static String get checkBill => _p('నా బిల్ చెక్ చేయండి', 'मेरा बिल जाँचें', 'Check my bill');
  static String get checking => _p('మీ పాలసీతో చెక్ చేస్తున్నాను…', 'पॉलिसी से जाँच रही हूँ…', 'Checking against your policy…');
  static String get trySample => _p('శాంపిల్ బిల్‌తో చూడండి', 'सैंपल बिल से देखें', 'Try a sample bill');
  static String get lastCheck => _p('చివరి చెక్ చూడండి', 'पिछली जाँच देखें', 'See last check');
  static String get couldNotCheck => _p('చెక్ కాలేదు. మళ్ళీ ప్రయత్నించండి.',
      'जाँच नहीं हो पाई। फिर कोशिश करें।', 'Could not check. Please try again.');
}

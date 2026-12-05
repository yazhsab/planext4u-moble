part of 'localization.dart';

enum RegistrationRewardText {
  title,
  headline,
  intro,
  checking,
  unavailable,
  loadingDescription,
  programUnavailable,
  registration,
  onboarding,
  permissions,
  verified,
  pending,
  notStarted,
  welcomeAward,
  referralAward,
  expiry,
  noAward,
  checkingAction,
  checkEligibility,
  refresh,
  retry,
  failure,
  signInRequired,
  ineligible,
  changed,
  programTitle,
  programUnknown,
  potential,
  policyVersion,
  observedAt,
  eligibilityFrom,
  welcomeOffer,
  senderOffer,
  recipientOffer,
  welcomeValidity,
  referralValidity,
  deviceLimit,
  distinctDevice,
  conditions,
  originalTerms,
  noWelcome,
  noReferral,
  days,
  hours,
  minutes,
  seconds,
}

const _registrationRewardTranslations = <String, Map<RegistrationRewardText, String>>{
  'en': {
    RegistrationRewardText.title: 'Welcome & referral rewards',
    RegistrationRewardText.headline: 'Your account rewards',
    RegistrationRewardText.intro:
        'See verified welcome and onboarding referral outcomes. Awarded points and their expiry appear after the wallet confirms them.',
    RegistrationRewardText.checking: 'Checking your rewards',
    RegistrationRewardText.unavailable: 'Rewards unavailable',
    RegistrationRewardText.loadingDescription:
        'Checking your account’s verified reward outcomes.',
    RegistrationRewardText.programUnavailable:
        'This reward program is not currently available. Previously awarded points keep their original terms.',
    RegistrationRewardText.registration: 'Registration',
    RegistrationRewardText.onboarding: 'Completed onboarding',
    RegistrationRewardText.permissions:
        'Optional location, advertising and analytics permissions are your choice and do not unlock welcome or referral rewards.',
    RegistrationRewardText.verified: 'Verified outcome',
    RegistrationRewardText.pending:
        'Confirmation pending. Points are not yet confirmed.',
    RegistrationRewardText.notStarted: 'No reward outcome recorded yet',
    RegistrationRewardText.welcomeAward: 'Welcome: {value} points awarded',
    RegistrationRewardText.referralAward: 'Referral: {value} points awarded',
    RegistrationRewardText.expiry: 'Original expiry: {value}',
    RegistrationRewardText.noAward:
        'No additional points were awarded for this completion.',
    RegistrationRewardText.checkingAction: 'Checking…',
    RegistrationRewardText.checkEligibility: 'Check eligibility',
    RegistrationRewardText.refresh: 'Refresh reward status',
    RegistrationRewardText.retry: 'Try again',
    RegistrationRewardText.failure:
        'Your reward outcome could not be confirmed. Try again.',
    RegistrationRewardText.signInRequired:
        'Sign in again to check your rewards.',
    RegistrationRewardText.ineligible:
        'Your account does not currently meet the reward conditions.',
    RegistrationRewardText.changed:
        'Reward details changed. Refresh your reward status.',
    RegistrationRewardText.programTitle: 'Current program rules',
    RegistrationRewardText.programUnknown:
        'Current program rules could not be loaded. Refresh to check before relying on any amounts.',
    RegistrationRewardText.potential:
        'These are possible awards under the current program, not points added to your wallet.',
    RegistrationRewardText.policyVersion:
        'Program {version} · revision {revision}',
    RegistrationRewardText.observedAt: 'Checked {value}',
    RegistrationRewardText.eligibilityFrom:
        'Registration eligibility starts {value}. Your account’s eligibility is verified separately.',
    RegistrationRewardText.welcomeOffer:
        'One-time welcome award: {value} points',
    RegistrationRewardText.senderOffer: 'Eligible referrer: {value} points',
    RegistrationRewardText.recipientOffer:
        'Eligible new member: {value} points',
    RegistrationRewardText.welcomeValidity:
        'Welcome points valid for {value} after the award',
    RegistrationRewardText.referralValidity:
        'Referral points valid for {value} after the award',
    RegistrationRewardText.deviceLimit:
        'Welcome award limit: {value} eligible accounts per registration device',
    RegistrationRewardText.distinctDevice:
        'Referral participants must use different registration devices.',
    RegistrationRewardText.conditions:
        'Registration or completed onboarding, a current sign-in and required account consents are verified by the server. Referrals require a valid code recorded before completion and a completed profile. No purchase is required.',
    RegistrationRewardText.originalTerms:
        'Previously awarded points keep the amount and expiry confirmed at the time. Points are separate from money.',
    RegistrationRewardText.noWelcome:
        'No welcome points are offered by this program.',
    RegistrationRewardText.noReferral:
        'No referral points are offered by this program.',
    RegistrationRewardText.days: '{value} days',
    RegistrationRewardText.hours: '{value} hours',
    RegistrationRewardText.minutes: '{value} minutes',
    RegistrationRewardText.seconds: '{value} seconds',
  },
  'ta': {
    RegistrationRewardText.title: 'வரவேற்பு மற்றும் பரிந்துரை வெகுமதிகள்',
    RegistrationRewardText.headline: 'உங்கள் கணக்கு வெகுமதிகள்',
    RegistrationRewardText.intro:
        'சரிபார்க்கப்பட்ட வரவேற்பு மற்றும் பதிவு நிறைவுப் பரிந்துரை முடிவுகளைப் பாருங்கள். பணப்பை உறுதிசெய்த பின் வழங்கிய புள்ளிகளும் காலாவதியும் காட்டப்படும்.',
    RegistrationRewardText.checking: 'வெகுமதிகள் சரிபார்க்கப்படுகின்றன',
    RegistrationRewardText.unavailable: 'வெகுமதிகள் கிடைக்கவில்லை',
    RegistrationRewardText.loadingDescription:
        'உங்கள் கணக்கின் உறுதிப்படுத்தப்பட்ட வெகுமதி முடிவுகள் சரிபார்க்கப்படுகின்றன.',
    RegistrationRewardText.programUnavailable:
        'இந்த வெகுமதித் திட்டம் தற்போது கிடைக்கவில்லை. முன்பு வழங்கிய புள்ளிகளின் அசல் விதிகள் தொடரும்.',
    RegistrationRewardText.registration: 'பதிவு',
    RegistrationRewardText.onboarding: 'கணக்கு அமைப்பு நிறைவு',
    RegistrationRewardText.permissions:
        'விருப்ப இருப்பிடம், விளம்பரம் மற்றும் பகுப்பாய்வு அனுமதிகள் உங்கள் தேர்வு. அவை வரவேற்பு அல்லது பரிந்துரை வெகுமதிகளைத் திறக்காது.',
    RegistrationRewardText.verified: 'உறுதிப்படுத்தப்பட்ட முடிவு',
    RegistrationRewardText.pending:
        'உறுதிப்படுத்தல் நிலுவையில் உள்ளது. புள்ளிகள் இன்னும் உறுதியாகவில்லை.',
    RegistrationRewardText.notStarted: 'வெகுமதி முடிவு இன்னும் பதிவாகவில்லை',
    RegistrationRewardText.welcomeAward:
        'வரவேற்பு: {value} புள்ளிகள் வழங்கப்பட்டன',
    RegistrationRewardText.referralAward:
        'பரிந்துரை: {value} புள்ளிகள் வழங்கப்பட்டன',
    RegistrationRewardText.expiry: 'அசல் காலாவதி: {value}',
    RegistrationRewardText.noAward:
        'இந்த நிறைவுக்கு கூடுதல் புள்ளிகள் வழங்கப்படவில்லை.',
    RegistrationRewardText.checkingAction: 'சரிபார்க்கப்படுகிறது…',
    RegistrationRewardText.checkEligibility: 'தகுதியைச் சரிபார்',
    RegistrationRewardText.refresh: 'வெகுமதி நிலையைப் புதுப்பி',
    RegistrationRewardText.retry: 'மீண்டும் முயல்க',
    RegistrationRewardText.failure:
        'வெகுமதி முடிவை உறுதிசெய்ய முடியவில்லை. மீண்டும் முயல்க.',
    RegistrationRewardText.signInRequired:
        'வெகுமதிகளைச் சரிபார்க்க மீண்டும் உள்நுழைக.',
    RegistrationRewardText.ineligible:
        'உங்கள் கணக்கு தற்போது வெகுமதி நிபந்தனைகளைப் பூர்த்திசெய்யவில்லை.',
    RegistrationRewardText.changed:
        'வெகுமதி விவரங்கள் மாறிவிட்டன. நிலையைப் புதுப்பிக்கவும்.',
    RegistrationRewardText.programTitle: 'தற்போதைய திட்ட விதிகள்',
    RegistrationRewardText.programUnknown:
        'தற்போதைய திட்ட விதிகளை ஏற்ற முடியவில்லை. தொகைகளை நம்புவதற்கு முன் புதுப்பித்துச் சரிபார்க்கவும்.',
    RegistrationRewardText.potential:
        'இவை தற்போதைய திட்டத்தில் கிடைக்கக்கூடிய வெகுமதிகள். பணப்பையில் சேர்க்கப்பட்ட புள்ளிகள் அல்ல.',
    RegistrationRewardText.policyVersion:
        'திட்டம் {version} · திருத்தம் {revision}',
    RegistrationRewardText.observedAt: 'சரிபார்த்த நேரம் {value}',
    RegistrationRewardText.eligibilityFrom:
        'பதிவுத் தகுதி தொடங்கும் நேரம் {value}. உங்கள் கணக்கின் தகுதி தனியாகச் சரிபார்க்கப்படும்.',
    RegistrationRewardText.welcomeOffer:
        'ஒருமுறை வரவேற்பு வெகுமதி: {value} புள்ளிகள்',
    RegistrationRewardText.senderOffer:
        'தகுதியுள்ள பரிந்துரையாளர்: {value} புள்ளிகள்',
    RegistrationRewardText.recipientOffer:
        'தகுதியுள்ள புதிய உறுப்பினர்: {value} புள்ளிகள்',
    RegistrationRewardText.welcomeValidity:
        'வழங்கிய பின் வரவேற்புப் புள்ளிகளின் செல்லுபடிக் காலம் {value}',
    RegistrationRewardText.referralValidity:
        'வழங்கிய பின் பரிந்துரைப் புள்ளிகளின் செல்லுபடிக் காலம் {value}',
    RegistrationRewardText.deviceLimit:
        'வரவேற்பு வரம்பு: பதிவு சாதனம் ஒன்றுக்கு {value} தகுதியுள்ள கணக்குகள்',
    RegistrationRewardText.distinctDevice:
        'பரிந்துரையில் பங்கேற்பவர்கள் வெவ்வேறு பதிவு சாதனங்களைப் பயன்படுத்த வேண்டும்.',
    RegistrationRewardText.conditions:
        'பதிவு அல்லது கணக்கு அமைப்பு நிறைவு, தற்போதைய உள்நுழைவு மற்றும் தேவையான கணக்கு ஒப்புதல்களைச் சேவையகம் சரிபார்க்கும். பரிந்துரைக்கு நிறைவுக்கு முன் பதிவான செல்லுபடியான குறியீடும் முழுமையான சுயவிவரமும் தேவை. பொருள் வாங்க வேண்டியதில்லை.',
    RegistrationRewardText.originalTerms:
        'முன்பு வழங்கிய புள்ளிகளின் உறுதிசெய்யப்பட்ட அளவும் காலாவதியும் மாறாது. புள்ளிகள் பணத்திலிருந்து தனியானவை.',
    RegistrationRewardText.noWelcome:
        'இந்தத் திட்டத்தில் வரவேற்புப் புள்ளிகள் வழங்கப்படுவதில்லை.',
    RegistrationRewardText.noReferral:
        'இந்தத் திட்டத்தில் பரிந்துரைப் புள்ளிகள் வழங்கப்படுவதில்லை.',
    RegistrationRewardText.days: '{value} நாட்கள்',
    RegistrationRewardText.hours: '{value} மணிநேரம்',
    RegistrationRewardText.minutes: '{value} நிமிடங்கள்',
    RegistrationRewardText.seconds: '{value} வினாடிகள்',
  },
  'hi': {
    RegistrationRewardText.title: 'स्वागत और रेफ़रल पुरस्कार',
    RegistrationRewardText.headline: 'आपके खाते के पुरस्कार',
    RegistrationRewardText.intro:
        'सत्यापित स्वागत और ऑनबोर्डिंग रेफ़रल परिणाम देखें। वॉलेट की पुष्टि के बाद दिए गए पॉइंट और उनकी समाप्ति दिखाई देती है।',
    RegistrationRewardText.checking: 'पुरस्कार जाँचे जा रहे हैं',
    RegistrationRewardText.unavailable: 'पुरस्कार उपलब्ध नहीं हैं',
    RegistrationRewardText.loadingDescription:
        'आपके खाते के सत्यापित पुरस्कार परिणाम जाँचे जा रहे हैं।',
    RegistrationRewardText.programUnavailable:
        'यह पुरस्कार कार्यक्रम अभी उपलब्ध नहीं है। पहले दिए गए पॉइंट की मूल शर्तें बनी रहेंगी।',
    RegistrationRewardText.registration: 'पंजीकरण',
    RegistrationRewardText.onboarding: 'ऑनबोर्डिंग पूरी',
    RegistrationRewardText.permissions:
        'वैकल्पिक स्थान, विज्ञापन और विश्लेषण अनुमतियाँ आपकी पसंद हैं। इनसे स्वागत या रेफ़रल पुरस्कार नहीं खुलते।',
    RegistrationRewardText.verified: 'सत्यापित परिणाम',
    RegistrationRewardText.pending:
        'पुष्टि बाकी है। पॉइंट की अभी पुष्टि नहीं हुई है।',
    RegistrationRewardText.notStarted: 'अभी कोई पुरस्कार परिणाम दर्ज नहीं है',
    RegistrationRewardText.welcomeAward: 'स्वागत: {value} पॉइंट दिए गए',
    RegistrationRewardText.referralAward: 'रेफ़रल: {value} पॉइंट दिए गए',
    RegistrationRewardText.expiry: 'मूल समाप्ति: {value}',
    RegistrationRewardText.noAward:
        'इस पूर्णता के लिए अतिरिक्त पॉइंट नहीं दिए गए।',
    RegistrationRewardText.checkingAction: 'जाँच हो रही है…',
    RegistrationRewardText.checkEligibility: 'पात्रता जाँचें',
    RegistrationRewardText.refresh: 'पुरस्कार स्थिति ताज़ा करें',
    RegistrationRewardText.retry: 'फिर कोशिश करें',
    RegistrationRewardText.failure:
        'पुरस्कार परिणाम की पुष्टि नहीं हो सकी। फिर कोशिश करें।',
    RegistrationRewardText.signInRequired:
        'पुरस्कार जाँचने के लिए फिर साइन इन करें।',
    RegistrationRewardText.ineligible:
        'आपका खाता अभी पुरस्कार की शर्तें पूरी नहीं करता।',
    RegistrationRewardText.changed:
        'पुरस्कार विवरण बदल गए हैं। स्थिति ताज़ा करें।',
    RegistrationRewardText.programTitle: 'कार्यक्रम के मौजूदा नियम',
    RegistrationRewardText.programUnknown:
        'मौजूदा नियम लोड नहीं हुए। किसी राशि पर भरोसा करने से पहले ताज़ा करके जाँचें।',
    RegistrationRewardText.potential:
        'ये मौजूदा कार्यक्रम के संभावित पुरस्कार हैं, वॉलेट में जोड़े गए पॉइंट नहीं।',
    RegistrationRewardText.policyVersion:
        'कार्यक्रम {version} · संशोधन {revision}',
    RegistrationRewardText.observedAt: 'जाँच का समय {value}',
    RegistrationRewardText.eligibilityFrom:
        'पंजीकरण पात्रता {value} से शुरू होती है। आपके खाते की पात्रता अलग से जाँची जाती है।',
    RegistrationRewardText.welcomeOffer:
        'एक बार मिलने वाला स्वागत पुरस्कार: {value} पॉइंट',
    RegistrationRewardText.senderOffer:
        'पात्र रेफ़रल भेजने वाला: {value} पॉइंट',
    RegistrationRewardText.recipientOffer: 'पात्र नया सदस्य: {value} पॉइंट',
    RegistrationRewardText.welcomeValidity:
        'स्वागत पॉइंट पुरस्कार मिलने के बाद {value} तक मान्य',
    RegistrationRewardText.referralValidity:
        'रेफ़रल पॉइंट पुरस्कार मिलने के बाद {value} तक मान्य',
    RegistrationRewardText.deviceLimit:
        'स्वागत पुरस्कार सीमा: हर पंजीकरण डिवाइस पर {value} पात्र खाते',
    RegistrationRewardText.distinctDevice:
        'रेफ़रल प्रतिभागियों को अलग पंजीकरण डिवाइस इस्तेमाल करने होंगे।',
    RegistrationRewardText.conditions:
        'सर्वर पंजीकरण या पूरी ऑनबोर्डिंग, मौजूदा साइन इन और आवश्यक खाता सहमतियाँ जाँचता है। रेफ़रल के लिए पूर्णता से पहले दर्ज मान्य कोड और पूरी प्रोफ़ाइल आवश्यक है। खरीदारी आवश्यक नहीं है।',
    RegistrationRewardText.originalTerms:
        'पहले दिए गए पॉइंट की पुष्टि की गई मात्रा और समाप्ति नहीं बदलती। पॉइंट पैसे से अलग हैं।',
    RegistrationRewardText.noWelcome:
        'इस कार्यक्रम में स्वागत पॉइंट नहीं मिलते।',
    RegistrationRewardText.noReferral:
        'इस कार्यक्रम में रेफ़रल पॉइंट नहीं मिलते।',
    RegistrationRewardText.days: '{value} दिन',
    RegistrationRewardText.hours: '{value} घंटे',
    RegistrationRewardText.minutes: '{value} मिनट',
    RegistrationRewardText.seconds: '{value} सेकंड',
  },
  'te': {
    RegistrationRewardText.title: 'స్వాగత మరియు రెఫరల్ రివార్డులు',
    RegistrationRewardText.headline: 'మీ ఖాతా రివార్డులు',
    RegistrationRewardText.intro:
        'ధృవీకరించిన స్వాగత, ఆన్‌బోర్డింగ్ రెఫరల్ ఫలితాలను చూడండి. వాలెట్ నిర్ధారించిన తర్వాత ఇచ్చిన పాయింట్లు, వాటి గడువు కనిపిస్తాయి.',
    RegistrationRewardText.checking: 'రివార్డులను తనిఖీ చేస్తున్నాం',
    RegistrationRewardText.unavailable: 'రివార్డులు అందుబాటులో లేవు',
    RegistrationRewardText.loadingDescription:
        'మీ ఖాతా ధృవీకరించిన రివార్డు ఫలితాలను తనిఖీ చేస్తున్నాం.',
    RegistrationRewardText.programUnavailable:
        'ఈ రివార్డు కార్యక్రమం ప్రస్తుతం అందుబాటులో లేదు. గతంలో ఇచ్చిన పాయింట్ల అసలు నిబంధనలు కొనసాగుతాయి.',
    RegistrationRewardText.registration: 'నమోదు',
    RegistrationRewardText.onboarding: 'ఆన్‌బోర్డింగ్ పూర్తయింది',
    RegistrationRewardText.permissions:
        'ఐచ్ఛిక స్థానం, ప్రకటనలు, విశ్లేషణ అనుమతులు మీ ఎంపిక. అవి స్వాగత లేదా రెఫరల్ రివార్డులను అందించవు.',
    RegistrationRewardText.verified: 'ధృవీకరించిన ఫలితం',
    RegistrationRewardText.pending:
        'నిర్ధారణ పెండింగ్‌లో ఉంది. పాయింట్లు ఇంకా నిర్ధారించలేదు.',
    RegistrationRewardText.notStarted: 'ఇంకా రివార్డు ఫలితం నమోదు కాలేదు',
    RegistrationRewardText.welcomeAward: 'స్వాగతం: {value} పాయింట్లు ఇచ్చారు',
    RegistrationRewardText.referralAward: 'రెఫరల్: {value} పాయింట్లు ఇచ్చారు',
    RegistrationRewardText.expiry: 'అసలు గడువు: {value}',
    RegistrationRewardText.noAward: 'ఈ పూర్తికి అదనపు పాయింట్లు ఇవ్వలేదు.',
    RegistrationRewardText.checkingAction: 'తనిఖీ చేస్తున్నాం…',
    RegistrationRewardText.checkEligibility: 'అర్హతను తనిఖీ చేయండి',
    RegistrationRewardText.refresh: 'రివార్డు స్థితిని రిఫ్రెష్ చేయండి',
    RegistrationRewardText.retry: 'మళ్లీ ప్రయత్నించండి',
    RegistrationRewardText.failure:
        'రివార్డు ఫలితాన్ని నిర్ధారించలేకపోయాం. మళ్లీ ప్రయత్నించండి.',
    RegistrationRewardText.signInRequired:
        'రివార్డులను తనిఖీ చేయడానికి మళ్లీ సైన్ ఇన్ చేయండి.',
    RegistrationRewardText.ineligible:
        'మీ ఖాతా ప్రస్తుతం రివార్డు నిబంధనలను నెరవేర్చలేదు.',
    RegistrationRewardText.changed:
        'రివార్డు వివరాలు మారాయి. స్థితిని రిఫ్రెష్ చేయండి.',
    RegistrationRewardText.programTitle: 'ప్రస్తుత కార్యక్రమ నియమాలు',
    RegistrationRewardText.programUnknown:
        'ప్రస్తుత నియమాలు లోడ్ కాలేదు. మొత్తాలను నమ్మే ముందు రిఫ్రెష్ చేసి తనిఖీ చేయండి.',
    RegistrationRewardText.potential:
        'ఇవి ప్రస్తుత కార్యక్రమంలో పొందగల రివార్డులు. వాలెట్‌లో జమ చేసిన పాయింట్లు కావు.',
    RegistrationRewardText.policyVersion:
        'కార్యక్రమం {version} · సవరణ {revision}',
    RegistrationRewardText.observedAt: 'తనిఖీ చేసిన సమయం {value}',
    RegistrationRewardText.eligibilityFrom:
        'నమోదు అర్హత {value} నుంచి మొదలవుతుంది. మీ ఖాతా అర్హతను విడిగా తనిఖీ చేస్తాం.',
    RegistrationRewardText.welcomeOffer:
        'ఒకసారి ఇచ్చే స్వాగత రివార్డు: {value} పాయింట్లు',
    RegistrationRewardText.senderOffer: 'అర్హత ఉన్న రెఫరర్: {value} పాయింట్లు',
    RegistrationRewardText.recipientOffer:
        'అర్హత ఉన్న కొత్త సభ్యుడు: {value} పాయింట్లు',
    RegistrationRewardText.welcomeValidity:
        'ఇచ్చిన తర్వాత స్వాగత పాయింట్ల గడువు {value}',
    RegistrationRewardText.referralValidity:
        'ఇచ్చిన తర్వాత రెఫరల్ పాయింట్ల గడువు {value}',
    RegistrationRewardText.deviceLimit:
        'స్వాగత రివార్డు పరిమితి: ఒక్క నమోదు పరికరానికి {value} అర్హమైన ఖాతాలు',
    RegistrationRewardText.distinctDevice:
        'రెఫరల్ పాల్గొనేవారు వేర్వేరు నమోదు పరికరాలను ఉపయోగించాలి.',
    RegistrationRewardText.conditions:
        'నమోదు లేదా పూర్తయిన ఆన్‌బోర్డింగ్, ప్రస్తుత సైన్ ఇన్, అవసరమైన ఖాతా సమ్మతులను సర్వర్ తనిఖీ చేస్తుంది. రెఫరల్‌కు పూర్తి కావడానికి ముందు నమోదైన చెల్లుబాటు కోడ్, పూర్తయిన ప్రొఫైల్ అవసరం. కొనుగోలు అవసరం లేదు.',
    RegistrationRewardText.originalTerms:
        'గతంలో ఇచ్చిన పాయింట్ల నిర్ధారించిన మొత్తం, గడువు మారవు. పాయింట్లు డబ్బు నుంచి వేరుగా ఉంటాయి.',
    RegistrationRewardText.noWelcome: 'ఈ కార్యక్రమంలో స్వాగత పాయింట్లు ఇవ్వరు.',
    RegistrationRewardText.noReferral:
        'ఈ కార్యక్రమంలో రెఫరల్ పాయింట్లు ఇవ్వరు.',
    RegistrationRewardText.days: '{value} రోజులు',
    RegistrationRewardText.hours: '{value} గంటలు',
    RegistrationRewardText.minutes: '{value} నిమిషాలు',
    RegistrationRewardText.seconds: '{value} సెకన్లు',
  },
  'kn': {
    RegistrationRewardText.title: 'ಸ್ವಾಗತ ಮತ್ತು ರೆಫರಲ್ ಬಹುಮಾನಗಳು',
    RegistrationRewardText.headline: 'ನಿಮ್ಮ ಖಾತೆಯ ಬಹುಮಾನಗಳು',
    RegistrationRewardText.intro:
        'ಪರಿಶೀಲಿಸಿದ ಸ್ವಾಗತ ಮತ್ತು ನೋಂದಣಿ ಪೂರ್ಣಗೊಳಿಸುವ ರೆಫರಲ್ ಫಲಿತಾಂಶಗಳನ್ನು ನೋಡಿ. ವಾಲೆಟ್ ದೃಢಪಡಿಸಿದ ಬಳಿಕ ನೀಡಿದ ಅಂಕಗಳು ಮತ್ತು ಮುಕ್ತಾಯ ಕಾಣಿಸುತ್ತವೆ.',
    RegistrationRewardText.checking: 'ಬಹುಮಾನಗಳನ್ನು ಪರಿಶೀಲಿಸಲಾಗುತ್ತಿದೆ',
    RegistrationRewardText.unavailable: 'ಬಹುಮಾನಗಳು ಲಭ್ಯವಿಲ್ಲ',
    RegistrationRewardText.loadingDescription:
        'ನಿಮ್ಮ ಖಾತೆಯ ದೃಢಪಡಿಸಿದ ಬಹುಮಾನ ಫಲಿತಾಂಶಗಳನ್ನು ಪರಿಶೀಲಿಸಲಾಗುತ್ತಿದೆ.',
    RegistrationRewardText.programUnavailable:
        'ಈ ಬಹುಮಾನ ಕಾರ್ಯಕ್ರಮ ಸದ್ಯ ಲಭ್ಯವಿಲ್ಲ. ಹಿಂದೆ ನೀಡಿದ ಅಂಕಗಳ ಮೂಲ ಷರತ್ತುಗಳು ಮುಂದುವರಿಯುತ್ತವೆ.',
    RegistrationRewardText.registration: 'ನೋಂದಣಿ',
    RegistrationRewardText.onboarding: 'ಖಾತೆ ಸಿದ್ಧತೆ ಪೂರ್ಣ',
    RegistrationRewardText.permissions:
        'ಐಚ್ಛಿಕ ಸ್ಥಳ, ಜಾಹೀರಾತು ಮತ್ತು ವಿಶ್ಲೇಷಣೆ ಅನುಮತಿಗಳು ನಿಮ್ಮ ಆಯ್ಕೆ. ಅವು ಸ್ವಾಗತ ಅಥವಾ ರೆಫರಲ್ ಬಹುಮಾನಗಳನ್ನು ತೆರೆಯುವುದಿಲ್ಲ.',
    RegistrationRewardText.verified: 'ಪರಿಶೀಲಿಸಿದ ಫಲಿತಾಂಶ',
    RegistrationRewardText.pending:
        'ದೃಢೀಕರಣ ಬಾಕಿಯಿದೆ. ಅಂಕಗಳು ಇನ್ನೂ ದೃಢಪಟ್ಟಿಲ್ಲ.',
    RegistrationRewardText.notStarted: 'ಇನ್ನೂ ಬಹುಮಾನ ಫಲಿತಾಂಶ ದಾಖಲಾಗಿಲ್ಲ',
    RegistrationRewardText.welcomeAward: 'ಸ್ವಾಗತ: {value} ಅಂಕಗಳನ್ನು ನೀಡಲಾಗಿದೆ',
    RegistrationRewardText.referralAward: 'ರೆಫರಲ್: {value} ಅಂಕಗಳನ್ನು ನೀಡಲಾಗಿದೆ',
    RegistrationRewardText.expiry: 'ಮೂಲ ಮುಕ್ತಾಯ: {value}',
    RegistrationRewardText.noAward:
        'ಈ ಪೂರ್ಣಗೊಳಿಸುವಿಕೆಗೆ ಹೆಚ್ಚುವರಿ ಅಂಕಗಳನ್ನು ನೀಡಿಲ್ಲ.',
    RegistrationRewardText.checkingAction: 'ಪರಿಶೀಲಿಸಲಾಗುತ್ತಿದೆ…',
    RegistrationRewardText.checkEligibility: 'ಅರ್ಹತೆ ಪರಿಶೀಲಿಸಿ',
    RegistrationRewardText.refresh: 'ಬಹುಮಾನ ಸ್ಥಿತಿ ನವೀಕರಿಸಿ',
    RegistrationRewardText.retry: 'ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ',
    RegistrationRewardText.failure:
        'ಬಹುಮಾನ ಫಲಿತಾಂಶ ದೃಢಪಡಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.',
    RegistrationRewardText.signInRequired:
        'ಬಹುಮಾನಗಳನ್ನು ಪರಿಶೀಲಿಸಲು ಮತ್ತೆ ಸೈನ್ ಇನ್ ಮಾಡಿ.',
    RegistrationRewardText.ineligible:
        'ನಿಮ್ಮ ಖಾತೆ ಸದ್ಯ ಬಹುಮಾನದ ಷರತ್ತುಗಳನ್ನು ಪೂರೈಸಿಲ್ಲ.',
    RegistrationRewardText.changed: 'ಬಹುಮಾನ ವಿವರಗಳು ಬದಲಾಗಿವೆ. ಸ್ಥಿತಿ ನವೀಕರಿಸಿ.',
    RegistrationRewardText.programTitle: 'ಪ್ರಸ್ತುತ ಕಾರ್ಯಕ್ರಮದ ನಿಯಮಗಳು',
    RegistrationRewardText.programUnknown:
        'ಪ್ರಸ್ತುತ ನಿಯಮಗಳು ಲೋಡ್ ಆಗಲಿಲ್ಲ. ಯಾವುದೇ ಮೊತ್ತ ನಂಬುವ ಮೊದಲು ನವೀಕರಿಸಿ ಪರಿಶೀಲಿಸಿ.',
    RegistrationRewardText.potential:
        'ಇವು ಪ್ರಸ್ತುತ ಕಾರ್ಯಕ್ರಮದಲ್ಲಿ ಸಿಗಬಹುದಾದ ಬಹುಮಾನಗಳು. ವಾಲೆಟ್‌ಗೆ ಸೇರಿಸಿದ ಅಂಕಗಳಲ್ಲ.',
    RegistrationRewardText.policyVersion:
        'ಕಾರ್ಯಕ್ರಮ {version} · ಪರಿಷ್ಕರಣೆ {revision}',
    RegistrationRewardText.observedAt: 'ಪರಿಶೀಲಿಸಿದ ಸಮಯ {value}',
    RegistrationRewardText.eligibilityFrom:
        'ನೋಂದಣಿ ಅರ್ಹತೆ {value} ರಿಂದ ಆರಂಭವಾಗುತ್ತದೆ. ನಿಮ್ಮ ಖಾತೆಯ ಅರ್ಹತೆಯನ್ನು ಪ್ರತ್ಯೇಕವಾಗಿ ಪರಿಶೀಲಿಸಲಾಗುತ್ತದೆ.',
    RegistrationRewardText.welcomeOffer:
        'ಒಮ್ಮೆ ಮಾತ್ರ ಸ್ವಾಗತ ಬಹುಮಾನ: {value} ಅಂಕಗಳು',
    RegistrationRewardText.senderOffer: 'ಅರ್ಹ ರೆಫರರ್: {value} ಅಂಕಗಳು',
    RegistrationRewardText.recipientOffer: 'ಅರ್ಹ ಹೊಸ ಸದಸ್ಯ: {value} ಅಂಕಗಳು',
    RegistrationRewardText.welcomeValidity:
        'ನೀಡಿದ ಬಳಿಕ ಸ್ವಾಗತ ಅಂಕಗಳ ಮಾನ್ಯತೆ {value}',
    RegistrationRewardText.referralValidity:
        'ನೀಡಿದ ಬಳಿಕ ರೆಫರಲ್ ಅಂಕಗಳ ಮಾನ್ಯತೆ {value}',
    RegistrationRewardText.deviceLimit:
        'ಸ್ವಾಗತ ಬಹುಮಾನದ ಮಿತಿ: ಪ್ರತಿ ನೋಂದಣಿ ಸಾಧನಕ್ಕೆ {value} ಅರ್ಹ ಖಾತೆಗಳು',
    RegistrationRewardText.distinctDevice:
        'ರೆಫರಲ್ ಪಾಲ್ಗೊಳ್ಳುವವರು ಬೇರೆ ನೋಂದಣಿ ಸಾಧನಗಳನ್ನು ಬಳಸಬೇಕು.',
    RegistrationRewardText.conditions:
        'ನೋಂದಣಿ ಅಥವಾ ಪೂರ್ಣ ಖಾತೆ ಸಿದ್ಧತೆ, ಪ್ರಸ್ತುತ ಸೈನ್ ಇನ್ ಮತ್ತು ಅಗತ್ಯ ಖಾತೆ ಸಮ್ಮತಿಗಳನ್ನು ಸರ್ವರ್ ಪರಿಶೀಲಿಸುತ್ತದೆ. ರೆಫರಲ್‌ಗೆ ಪೂರ್ಣಗೊಳಿಸುವ ಮೊದಲು ದಾಖಲಿಸಿದ ಮಾನ್ಯ ಕೋಡ್ ಮತ್ತು ಪೂರ್ಣ ಪ್ರೊಫೈಲ್ ಅಗತ್ಯ. ಖರೀದಿ ಅಗತ್ಯವಿಲ್ಲ.',
    RegistrationRewardText.originalTerms:
        'ಹಿಂದೆ ನೀಡಿದ ಅಂಕಗಳ ದೃಢಪಡಿಸಿದ ಮೊತ್ತ ಮತ್ತು ಮುಕ್ತಾಯ ಬದಲಾಗುವುದಿಲ್ಲ. ಅಂಕಗಳು ಹಣದಿಂದ ಪ್ರತ್ಯೇಕ.',
    RegistrationRewardText.noWelcome:
        'ಈ ಕಾರ್ಯಕ್ರಮದಲ್ಲಿ ಸ್ವಾಗತ ಅಂಕಗಳನ್ನು ನೀಡುವುದಿಲ್ಲ.',
    RegistrationRewardText.noReferral:
        'ಈ ಕಾರ್ಯಕ್ರಮದಲ್ಲಿ ರೆಫರಲ್ ಅಂಕಗಳನ್ನು ನೀಡುವುದಿಲ್ಲ.',
    RegistrationRewardText.days: '{value} ದಿನಗಳು',
    RegistrationRewardText.hours: '{value} ಗಂಟೆಗಳು',
    RegistrationRewardText.minutes: '{value} ನಿಮಿಷಗಳು',
    RegistrationRewardText.seconds: '{value} ಸೆಕೆಂಡುಗಳು',
  },
  'ml': {
    RegistrationRewardText.title: 'സ്വാഗത റെഫറൽ പ്രതിഫലങ്ങൾ',
    RegistrationRewardText.headline: 'നിങ്ങളുടെ അക്കൗണ്ട് പ്രതിഫലങ്ങൾ',
    RegistrationRewardText.intro:
        'പരിശോധിച്ച സ്വാഗത, ഓൺബോർഡിംഗ് റെഫറൽ ഫലങ്ങൾ കാണുക. വാലറ്റ് സ്ഥിരീകരിച്ച ശേഷം നൽകിയ പോയിന്റുകളും കാലാവധിയും കാണാം.',
    RegistrationRewardText.checking: 'പ്രതിഫലങ്ങൾ പരിശോധിക്കുന്നു',
    RegistrationRewardText.unavailable: 'പ്രതിഫലങ്ങൾ ലഭ്യമല്ല',
    RegistrationRewardText.loadingDescription:
        'നിങ്ങളുടെ അക്കൗണ്ടിലെ സ്ഥിരീകരിച്ച പ്രതിഫല ഫലങ്ങൾ പരിശോധിക്കുന്നു.',
    RegistrationRewardText.programUnavailable:
        'ഈ പ്രതിഫല പദ്ധതി ഇപ്പോൾ ലഭ്യമല്ല. മുമ്പ് നൽകിയ പോയിന്റുകളുടെ ആദ്യ നിബന്ധനകൾ തുടരും.',
    RegistrationRewardText.registration: 'രജിസ്ട്രേഷൻ',
    RegistrationRewardText.onboarding: 'ഓൺബോർഡിംഗ് പൂർത്തിയായി',
    RegistrationRewardText.permissions:
        'ഐച്ഛിക സ്ഥാനം, പരസ്യം, വിശകലനം അനുമതികൾ നിങ്ങളുടെ തിരഞ്ഞെടുപ്പാണ്. അവ സ്വാഗത റെഫറൽ പ്രതിഫലങ്ങൾ തുറക്കില്ല.',
    RegistrationRewardText.verified: 'പരിശോധിച്ച ഫലം',
    RegistrationRewardText.pending:
        'സ്ഥിരീകരണം ബാക്കി. പോയിന്റുകൾ ഇതുവരെ സ്ഥിരീകരിച്ചിട്ടില്ല.',
    RegistrationRewardText.notStarted:
        'പ്രതിഫല ഫലം ഇതുവരെ രേഖപ്പെടുത്തിയിട്ടില്ല',
    RegistrationRewardText.welcomeAward: 'സ്വാഗതം: {value} പോയിന്റുകൾ നൽകി',
    RegistrationRewardText.referralAward: 'റെഫറൽ: {value} പോയിന്റുകൾ നൽകി',
    RegistrationRewardText.expiry: 'ആദ്യ കാലാവധി: {value}',
    RegistrationRewardText.noAward:
        'ഈ പൂർത്തീകരണത്തിന് അധിക പോയിന്റുകൾ നൽകിയിട്ടില്ല.',
    RegistrationRewardText.checkingAction: 'പരിശോധിക്കുന്നു…',
    RegistrationRewardText.checkEligibility: 'യോഗ്യത പരിശോധിക്കുക',
    RegistrationRewardText.refresh: 'പ്രതിഫല നില പുതുക്കുക',
    RegistrationRewardText.retry: 'വീണ്ടും ശ്രമിക്കുക',
    RegistrationRewardText.failure:
        'പ്രതിഫല ഫലം സ്ഥിരീകരിക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
    RegistrationRewardText.signInRequired:
        'പ്രതിഫലങ്ങൾ പരിശോധിക്കാൻ വീണ്ടും സൈൻ ഇൻ ചെയ്യുക.',
    RegistrationRewardText.ineligible:
        'നിങ്ങളുടെ അക്കൗണ്ട് ഇപ്പോൾ പ്രതിഫല നിബന്ധനകൾ പാലിക്കുന്നില്ല.',
    RegistrationRewardText.changed: 'പ്രതിഫല വിവരങ്ങൾ മാറി. നില പുതുക്കുക.',
    RegistrationRewardText.programTitle: 'നിലവിലെ പദ്ധതി നിയമങ്ങൾ',
    RegistrationRewardText.programUnknown:
        'നിലവിലെ നിയമങ്ങൾ ലോഡ് ചെയ്യാനായില്ല. തുകകൾ ആശ്രയിക്കുന്നതിന് മുമ്പ് പുതുക്കി പരിശോധിക്കുക.',
    RegistrationRewardText.potential:
        'ഇവ നിലവിലെ പദ്ധതിയിൽ ലഭിക്കാവുന്ന പ്രതിഫലങ്ങളാണ്. വാലറ്റിൽ ചേർത്ത പോയിന്റുകളല്ല.',
    RegistrationRewardText.policyVersion:
        'പദ്ധതി {version} · പരിഷ്കരണം {revision}',
    RegistrationRewardText.observedAt: 'പരിശോധിച്ച സമയം {value}',
    RegistrationRewardText.eligibilityFrom:
        'രജിസ്ട്രേഷൻ യോഗ്യത {value} മുതൽ തുടങ്ങുന്നു. നിങ്ങളുടെ അക്കൗണ്ടിന്റെ യോഗ്യത വേറിട്ട് പരിശോധിക്കും.',
    RegistrationRewardText.welcomeOffer:
        'ഒറ്റത്തവണ സ്വാഗത പ്രതിഫലം: {value} പോയിന്റുകൾ',
    RegistrationRewardText.senderOffer: 'യോഗ്യനായ റെഫറർ: {value} പോയിന്റുകൾ',
    RegistrationRewardText.recipientOffer:
        'യോഗ്യനായ പുതിയ അംഗം: {value} പോയിന്റുകൾ',
    RegistrationRewardText.welcomeValidity:
        'നൽകിയ ശേഷം സ്വാഗത പോയിന്റുകളുടെ കാലാവധി {value}',
    RegistrationRewardText.referralValidity:
        'നൽകിയ ശേഷം റെഫറൽ പോയിന്റുകളുടെ കാലാവധി {value}',
    RegistrationRewardText.deviceLimit:
        'സ്വാഗത പരിധി: ഓരോ രജിസ്ട്രേഷൻ ഉപകരണത്തിനും {value} യോഗ്യമായ അക്കൗണ്ടുകൾ',
    RegistrationRewardText.distinctDevice:
        'റെഫറൽ പങ്കാളികൾ വ്യത്യസ്ത രജിസ്ട്രേഷൻ ഉപകരണങ്ങൾ ഉപയോഗിക്കണം.',
    RegistrationRewardText.conditions:
        'രജിസ്ട്രേഷൻ അല്ലെങ്കിൽ പൂർത്തിയായ ഓൺബോർഡിംഗ്, നിലവിലെ സൈൻ ഇൻ, ആവശ്യമായ അക്കൗണ്ട് സമ്മതങ്ങൾ എന്നിവ സർവർ പരിശോധിക്കും. റെഫറലിന് പൂർത്തീകരണത്തിന് മുമ്പ് രേഖപ്പെടുത്തിയ സാധുവായ കോഡും പൂർണ പ്രൊഫൈലും വേണം. വാങ്ങൽ ആവശ്യമില്ല.',
    RegistrationRewardText.originalTerms:
        'മുമ്പ് നൽകിയ പോയിന്റുകളുടെ സ്ഥിരീകരിച്ച അളവും കാലാവധിയും മാറില്ല. പോയിന്റുകൾ പണത്തിൽ നിന്ന് വേറെയാണ്.',
    RegistrationRewardText.noWelcome:
        'ഈ പദ്ധതിയിൽ സ്വാഗത പോയിന്റുകൾ നൽകുന്നില്ല.',
    RegistrationRewardText.noReferral:
        'ഈ പദ്ധതിയിൽ റെഫറൽ പോയിന്റുകൾ നൽകുന്നില്ല.',
    RegistrationRewardText.days: '{value} ദിവസം',
    RegistrationRewardText.hours: '{value} മണിക്കൂർ',
    RegistrationRewardText.minutes: '{value} മിനിറ്റ്',
    RegistrationRewardText.seconds: '{value} സെക്കൻഡ്',
  },
  'mr': {
    RegistrationRewardText.title: 'स्वागत आणि रेफरल बक्षिसे',
    RegistrationRewardText.headline: 'तुमच्या खात्याची बक्षिसे',
    RegistrationRewardText.intro:
        'पडताळलेले स्वागत आणि ऑनबोर्डिंग रेफरल निकाल पाहा. वॉलेटने पुष्टी केल्यावर दिलेले पॉइंट आणि त्यांची मुदत दिसेल.',
    RegistrationRewardText.checking: 'बक्षिसे तपासत आहे',
    RegistrationRewardText.unavailable: 'बक्षिसे उपलब्ध नाहीत',
    RegistrationRewardText.loadingDescription:
        'तुमच्या खात्याचे पुष्टी केलेले बक्षीस निकाल तपासत आहे.',
    RegistrationRewardText.programUnavailable:
        'हा बक्षीस कार्यक्रम सध्या उपलब्ध नाही. आधी दिलेल्या पॉइंटच्या मूळ अटी कायम राहतील.',
    RegistrationRewardText.registration: 'नोंदणी',
    RegistrationRewardText.onboarding: 'ऑनबोर्डिंग पूर्ण',
    RegistrationRewardText.permissions:
        'ऐच्छिक स्थान, जाहिरात आणि विश्लेषण परवानग्या तुमची निवड आहे. त्यांमुळे स्वागत किंवा रेफरल बक्षिसे मिळत नाहीत.',
    RegistrationRewardText.verified: 'पडताळलेला निकाल',
    RegistrationRewardText.pending:
        'पुष्टी बाकी आहे. पॉइंटची अजून पुष्टी झालेली नाही.',
    RegistrationRewardText.notStarted: 'अद्याप बक्षीस निकाल नोंदलेला नाही',
    RegistrationRewardText.welcomeAward: 'स्वागत: {value} पॉइंट दिले',
    RegistrationRewardText.referralAward: 'रेफरल: {value} पॉइंट दिले',
    RegistrationRewardText.expiry: 'मूळ मुदत: {value}',
    RegistrationRewardText.noAward: 'या पूर्ततेसाठी अतिरिक्त पॉइंट दिले नाहीत.',
    RegistrationRewardText.checkingAction: 'तपासत आहे…',
    RegistrationRewardText.checkEligibility: 'पात्रता तपासा',
    RegistrationRewardText.refresh: 'बक्षीस स्थिती ताजी करा',
    RegistrationRewardText.retry: 'पुन्हा प्रयत्न करा',
    RegistrationRewardText.failure:
        'बक्षीस निकालाची पुष्टी झाली नाही. पुन्हा प्रयत्न करा.',
    RegistrationRewardText.signInRequired:
        'बक्षिसे तपासण्यासाठी पुन्हा साइन इन करा.',
    RegistrationRewardText.ineligible:
        'तुमचे खाते सध्या बक्षिसाच्या अटी पूर्ण करत नाही.',
    RegistrationRewardText.changed: 'बक्षीस तपशील बदलले. स्थिती ताजी करा.',
    RegistrationRewardText.programTitle: 'कार्यक्रमाचे सध्याचे नियम',
    RegistrationRewardText.programUnknown:
        'सध्याचे नियम लोड झाले नाहीत. कोणत्याही रकमेवर विश्वास ठेवण्यापूर्वी ताजी माहिती तपासा.',
    RegistrationRewardText.potential:
        'ही सध्याच्या कार्यक्रमातील संभाव्य बक्षिसे आहेत, वॉलेटमध्ये जमा झालेले पॉइंट नाहीत.',
    RegistrationRewardText.policyVersion:
        'कार्यक्रम {version} · सुधारणा {revision}',
    RegistrationRewardText.observedAt: 'तपासणीची वेळ {value}',
    RegistrationRewardText.eligibilityFrom:
        'नोंदणी पात्रता {value} पासून सुरू होते. तुमच्या खात्याची पात्रता वेगळी तपासली जाते.',
    RegistrationRewardText.welcomeOffer:
        'एकदाच मिळणारे स्वागत बक्षीस: {value} पॉइंट',
    RegistrationRewardText.senderOffer: 'पात्र रेफरल पाठवणारा: {value} पॉइंट',
    RegistrationRewardText.recipientOffer: 'पात्र नवीन सदस्य: {value} पॉइंट',
    RegistrationRewardText.welcomeValidity:
        'दिल्यानंतर स्वागत पॉइंटची मुदत {value}',
    RegistrationRewardText.referralValidity:
        'दिल्यानंतर रेफरल पॉइंटची मुदत {value}',
    RegistrationRewardText.deviceLimit:
        'स्वागत मर्यादा: प्रत्येक नोंदणी उपकरणावर {value} पात्र खाती',
    RegistrationRewardText.distinctDevice:
        'रेफरल सहभागी वेगवेगळी नोंदणी उपकरणे वापरणे आवश्यक आहे.',
    RegistrationRewardText.conditions:
        'नोंदणी किंवा पूर्ण ऑनबोर्डिंग, सध्याचे साइन इन आणि आवश्यक खाते संमती सर्व्हर तपासतो. रेफरलसाठी पूर्ततेपूर्वी नोंदवलेला वैध कोड आणि पूर्ण प्रोफाइल आवश्यक आहे. खरेदी आवश्यक नाही.',
    RegistrationRewardText.originalTerms:
        'आधी दिलेल्या पॉइंटची पुष्टी केलेली संख्या आणि मुदत बदलत नाही. पॉइंट पैशांपासून वेगळे आहेत.',
    RegistrationRewardText.noWelcome:
        'या कार्यक्रमात स्वागत पॉइंट दिले जात नाहीत.',
    RegistrationRewardText.noReferral:
        'या कार्यक्रमात रेफरल पॉइंट दिले जात नाहीत.',
    RegistrationRewardText.days: '{value} दिवस',
    RegistrationRewardText.hours: '{value} तास',
    RegistrationRewardText.minutes: '{value} मिनिटे',
    RegistrationRewardText.seconds: '{value} सेकंद',
  },
  'bn': {
    RegistrationRewardText.title: 'স্বাগত ও রেফারেল পুরস্কার',
    RegistrationRewardText.headline: 'আপনার অ্যাকাউন্টের পুরস্কার',
    RegistrationRewardText.intro:
        'যাচাই করা স্বাগত ও অনবোর্ডিং রেফারেলের ফল দেখুন। ওয়ালেট নিশ্চিত করলে দেওয়া পয়েন্ট ও মেয়াদ দেখা যাবে।',
    RegistrationRewardText.checking: 'পুরস্কার যাচাই করা হচ্ছে',
    RegistrationRewardText.unavailable: 'পুরস্কার উপলব্ধ নেই',
    RegistrationRewardText.loadingDescription:
        'আপনার অ্যাকাউন্টের নিশ্চিত পুরস্কারের ফল যাচাই করা হচ্ছে।',
    RegistrationRewardText.programUnavailable:
        'এই পুরস্কার কর্মসূচি এখন উপলব্ধ নেই। আগে দেওয়া পয়েন্টের মূল শর্ত বজায় থাকবে।',
    RegistrationRewardText.registration: 'নিবন্ধন',
    RegistrationRewardText.onboarding: 'অনবোর্ডিং সম্পূর্ণ',
    RegistrationRewardText.permissions:
        'ঐচ্ছিক অবস্থান, বিজ্ঞাপন ও বিশ্লেষণ অনুমতি আপনার পছন্দ। এগুলি স্বাগত বা রেফারেল পুরস্কার পাওয়ার শর্ত নয়।',
    RegistrationRewardText.verified: 'যাচাই করা ফল',
    RegistrationRewardText.pending:
        'নিশ্চিতকরণ বাকি। পয়েন্ট এখনও নিশ্চিত নয়।',
    RegistrationRewardText.notStarted: 'এখনও কোনো পুরস্কারের ফল নথিভুক্ত হয়নি',
    RegistrationRewardText.welcomeAward:
        'স্বাগত: {value} পয়েন্ট দেওয়া হয়েছে',
    RegistrationRewardText.referralAward:
        'রেফারেল: {value} পয়েন্ট দেওয়া হয়েছে',
    RegistrationRewardText.expiry: 'মূল মেয়াদ: {value}',
    RegistrationRewardText.noAward:
        'এই সম্পূর্ণতার জন্য অতিরিক্ত পয়েন্ট দেওয়া হয়নি।',
    RegistrationRewardText.checkingAction: 'যাচাই হচ্ছে…',
    RegistrationRewardText.checkEligibility: 'যোগ্যতা যাচাই করুন',
    RegistrationRewardText.refresh: 'পুরস্কারের স্থিতি রিফ্রেশ করুন',
    RegistrationRewardText.retry: 'আবার চেষ্টা করুন',
    RegistrationRewardText.failure:
        'পুরস্কারের ফল নিশ্চিত করা যায়নি। আবার চেষ্টা করুন।',
    RegistrationRewardText.signInRequired:
        'পুরস্কার যাচাই করতে আবার সাইন ইন করুন।',
    RegistrationRewardText.ineligible:
        'আপনার অ্যাকাউন্ট এখন পুরস্কারের শর্ত পূরণ করে না।',
    RegistrationRewardText.changed:
        'পুরস্কারের তথ্য বদলেছে। স্থিতি রিফ্রেশ করুন।',
    RegistrationRewardText.programTitle: 'কর্মসূচির বর্তমান নিয়ম',
    RegistrationRewardText.programUnknown:
        'বর্তমান নিয়ম লোড হয়নি। কোনো পরিমাণের উপর নির্ভর করার আগে রিফ্রেশ করে যাচাই করুন।',
    RegistrationRewardText.potential:
        'এগুলি বর্তমান কর্মসূচির সম্ভাব্য পুরস্কার, ওয়ালেটে যোগ হওয়া পয়েন্ট নয়।',
    RegistrationRewardText.policyVersion:
        'কর্মসূচি {version} · সংশোধন {revision}',
    RegistrationRewardText.observedAt: 'যাচাইয়ের সময় {value}',
    RegistrationRewardText.eligibilityFrom:
        'নিবন্ধনের যোগ্যতা শুরু {value} থেকে। আপনার অ্যাকাউন্টের যোগ্যতা আলাদাভাবে যাচাই করা হয়।',
    RegistrationRewardText.welcomeOffer:
        'একবারের স্বাগত পুরস্কার: {value} পয়েন্ট',
    RegistrationRewardText.senderOffer: 'যোগ্য রেফারেলদাতা: {value} পয়েন্ট',
    RegistrationRewardText.recipientOffer: 'যোগ্য নতুন সদস্য: {value} পয়েন্ট',
    RegistrationRewardText.welcomeValidity:
        'দেওয়ার পরে স্বাগত পয়েন্টের মেয়াদ {value}',
    RegistrationRewardText.referralValidity:
        'দেওয়ার পরে রেফারেল পয়েন্টের মেয়াদ {value}',
    RegistrationRewardText.deviceLimit:
        'স্বাগত সীমা: প্রতি নিবন্ধন ডিভাইসে {value} যোগ্য অ্যাকাউন্ট',
    RegistrationRewardText.distinctDevice:
        'রেফারেল অংশগ্রহণকারীদের আলাদা নিবন্ধন ডিভাইস ব্যবহার করতে হবে।',
    RegistrationRewardText.conditions:
        'সার্ভার নিবন্ধন বা সম্পূর্ণ অনবোর্ডিং, বর্তমান সাইন ইন ও প্রয়োজনীয় অ্যাকাউন্ট সম্মতি যাচাই করে। রেফারেলের জন্য সম্পূর্ণতার আগে নথিভুক্ত বৈধ কোড ও সম্পূর্ণ প্রোফাইল দরকার। কেনাকাটা প্রয়োজন নয়।',
    RegistrationRewardText.originalTerms:
        'আগে দেওয়া পয়েন্টের নিশ্চিত পরিমাণ ও মেয়াদ বদলায় না। পয়েন্ট টাকা থেকে আলাদা।',
    RegistrationRewardText.noWelcome:
        'এই কর্মসূচিতে স্বাগত পয়েন্ট দেওয়া হয় না।',
    RegistrationRewardText.noReferral:
        'এই কর্মসূচিতে রেফারেল পয়েন্ট দেওয়া হয় না।',
    RegistrationRewardText.days: '{value} দিন',
    RegistrationRewardText.hours: '{value} ঘণ্টা',
    RegistrationRewardText.minutes: '{value} মিনিট',
    RegistrationRewardText.seconds: '{value} সেকেন্ড',
  },
  'gu': {
    RegistrationRewardText.title: 'સ્વાગત અને રેફરલ પુરસ્કારો',
    RegistrationRewardText.headline: 'તમારા ખાતાના પુરસ્કારો',
    RegistrationRewardText.intro:
        'ચકાસેલા સ્વાગત અને ઓનબોર્ડિંગ રેફરલ પરિણામો જુઓ. વૉલેટ પુષ્ટિ કરે પછી આપેલા પૉઇન્ટ અને તેમની મુદત દેખાશે.',
    RegistrationRewardText.checking: 'પુરસ્કારો ચકાસી રહ્યા છીએ',
    RegistrationRewardText.unavailable: 'પુરસ્કારો ઉપલબ્ધ નથી',
    RegistrationRewardText.loadingDescription:
        'તમારા ખાતાના પુષ્ટિ થયેલા પુરસ્કાર પરિણામો ચકાસી રહ્યા છીએ.',
    RegistrationRewardText.programUnavailable:
        'આ પુરસ્કાર કાર્યક્રમ હાલમાં ઉપલબ્ધ નથી. અગાઉ આપેલા પૉઇન્ટની મૂળ શરતો ચાલુ રહેશે.',
    RegistrationRewardText.registration: 'નોંધણી',
    RegistrationRewardText.onboarding: 'ઓનબોર્ડિંગ પૂર્ણ',
    RegistrationRewardText.permissions:
        'વૈકલ્પિક સ્થાન, જાહેરાત અને વિશ્લેષણની મંજૂરી તમારી પસંદગી છે. તેનાથી સ્વાગત કે રેફરલ પુરસ્કારો ખુલતા નથી.',
    RegistrationRewardText.verified: 'ચકાસેલું પરિણામ',
    RegistrationRewardText.pending:
        'પુષ્ટિ બાકી છે. પૉઇન્ટની હજી પુષ્ટિ થઈ નથી.',
    RegistrationRewardText.notStarted: 'હજી કોઈ પુરસ્કાર પરિણામ નોંધાયું નથી',
    RegistrationRewardText.welcomeAward: 'સ્વાગત: {value} પૉઇન્ટ આપ્યા',
    RegistrationRewardText.referralAward: 'રેફરલ: {value} પૉઇન્ટ આપ્યા',
    RegistrationRewardText.expiry: 'મૂળ મુદત: {value}',
    RegistrationRewardText.noAward: 'આ પૂર્ણતા માટે વધારાના પૉઇન્ટ આપ્યા નથી.',
    RegistrationRewardText.checkingAction: 'ચકાસી રહ્યા છીએ…',
    RegistrationRewardText.checkEligibility: 'પાત્રતા ચકાસો',
    RegistrationRewardText.refresh: 'પુરસ્કારની સ્થિતિ તાજી કરો',
    RegistrationRewardText.retry: 'ફરી પ્રયાસ કરો',
    RegistrationRewardText.failure:
        'પુરસ્કાર પરિણામની પુષ્ટિ થઈ શકી નથી. ફરી પ્રયાસ કરો.',
    RegistrationRewardText.signInRequired: 'પુરસ્કારો ચકાસવા ફરી સાઇન ઇન કરો.',
    RegistrationRewardText.ineligible:
        'તમારું ખાતું હાલમાં પુરસ્કારની શરતો પૂર્ણ કરતું નથી.',
    RegistrationRewardText.changed:
        'પુરસ્કારની વિગતો બદલાઈ છે. સ્થિતિ તાજી કરો.',
    RegistrationRewardText.programTitle: 'કાર્યક્રમના હાલના નિયમો',
    RegistrationRewardText.programUnknown:
        'હાલના નિયમો લોડ થયા નથી. કોઈ રકમ પર આધાર રાખતા પહેલાં તાજી માહિતી ચકાસો.',
    RegistrationRewardText.potential:
        'આ હાલના કાર્યક્રમના સંભવિત પુરસ્કારો છે, વૉલેટમાં ઉમેરેલા પૉઇન્ટ નથી.',
    RegistrationRewardText.policyVersion:
        'કાર્યક્રમ {version} · સુધારો {revision}',
    RegistrationRewardText.observedAt: 'ચકાસણીનો સમય {value}',
    RegistrationRewardText.eligibilityFrom:
        'નોંધણીની પાત્રતા {value} થી શરૂ થાય છે. તમારા ખાતાની પાત્રતા અલગથી ચકાસાય છે.',
    RegistrationRewardText.welcomeOffer:
        'એક વખતનો સ્વાગત પુરસ્કાર: {value} પૉઇન્ટ',
    RegistrationRewardText.senderOffer: 'પાત્ર રેફર કરનાર: {value} પૉઇન્ટ',
    RegistrationRewardText.recipientOffer: 'પાત્ર નવો સભ્ય: {value} પૉઇન્ટ',
    RegistrationRewardText.welcomeValidity:
        'આપ્યા પછી સ્વાગત પૉઇન્ટની મુદત {value}',
    RegistrationRewardText.referralValidity:
        'આપ્યા પછી રેફરલ પૉઇન્ટની મુદત {value}',
    RegistrationRewardText.deviceLimit:
        'સ્વાગત મર્યાદા: દરેક નોંધણી ઉપકરણ પર {value} પાત્ર ખાતાં',
    RegistrationRewardText.distinctDevice:
        'રેફરલના સહભાગીઓએ અલગ નોંધણી ઉપકરણો વાપરવા પડશે.',
    RegistrationRewardText.conditions:
        'સર્વર નોંધણી અથવા પૂર્ણ ઓનબોર્ડિંગ, હાલનું સાઇન ઇન અને જરૂરી ખાતા સંમતિ ચકાસે છે. રેફરલ માટે પૂર્ણતા પહેલાં નોંધાયેલ માન્ય કોડ અને સંપૂર્ણ પ્રોફાઇલ જરૂરી છે. ખરીદી જરૂરી નથી.',
    RegistrationRewardText.originalTerms:
        'અગાઉ આપેલા પૉઇન્ટની પુષ્ટિ કરેલી સંખ્યા અને મુદત બદલાતી નથી. પૉઇન્ટ પૈસાથી અલગ છે.',
    RegistrationRewardText.noWelcome: 'આ કાર્યક્રમમાં સ્વાગત પૉઇન્ટ અપાતા નથી.',
    RegistrationRewardText.noReferral: 'આ કાર્યક્રમમાં રેફરલ પૉઇન્ટ અપાતા નથી.',
    RegistrationRewardText.days: '{value} દિવસ',
    RegistrationRewardText.hours: '{value} કલાક',
    RegistrationRewardText.minutes: '{value} મિનિટ',
    RegistrationRewardText.seconds: '{value} સેકન્ડ',
  },
};

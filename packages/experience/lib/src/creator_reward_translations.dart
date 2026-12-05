part of 'localization.dart';

enum CreatorRewardText {
  title,
  headline,
  intro,
  unavailable,
  enrolled,
  joinTitle,
  consentRequired,
  refreshRequired,
  verifyingDescription,
  joinDescription,
  updating,
  refreshEnrollment,
  leave,
  join,
  eligibilityUnknown,
  loadFailed,
  enrollmentUnknown,
  history,
  historyEmpty,
  loadMore,
  points,
  metricViews,
  metricLikes,
  metricComments,
  metricShares,
  metricFollowers,
  sourcePosts,
  sourceReels,
  sourceCreator,
  stateApplied,
  stateBudget,
  statePending,
  stateExpired,
  stateRejected,
  stateReview,
  revision,
  published,
  minimumView,
  expiryDuration,
  dailyLimit,
  dailyReset,
  conditions,
  threshold,
  possibleAward,
  actors,
  earnedAt,
  acceptedFollows,
  entryDescription,
  day,
  hour,
  minute,
  second,
}

const _creatorRewardTranslations = <String, Map<CreatorRewardText, String>>{
  'en': {
    CreatorRewardText.title: "Creator rewards",
    CreatorRewardText.headline: "Create. Connect. Earn points.",
    CreatorRewardText.intro:
        "Verified interactions on your published content can earn points under the current program. Points are separate from money in your wallet.",
    CreatorRewardText.unavailable: "Program currently unavailable",
    CreatorRewardText.enrolled: "You are enrolled",
    CreatorRewardText.joinTitle: "Join creator rewards",
    CreatorRewardText.consentRequired:
        "A current sign-in and analytics permission are required for new awards. Manage analytics in Account privacy.",
    CreatorRewardText.refreshRequired:
        "Refresh your enrollment to keep your eligibility current.",
    CreatorRewardText.verifyingDescription:
        "We verify qualifying activity before adding points.",
    CreatorRewardText.joinDescription:
        "Joining lets eligible activity on your published content be reviewed for points.",
    CreatorRewardText.updating: "Updating…",
    CreatorRewardText.refreshEnrollment: "Refresh enrollment",
    CreatorRewardText.leave: "Leave program",
    CreatorRewardText.join: "Join program",
    CreatorRewardText.eligibilityUnknown:
        "Eligibility could not be confirmed. Refresh your details.",
    CreatorRewardText.loadFailed:
        "Creator rewards could not be loaded. Please try again.",
    CreatorRewardText.enrollmentUnknown:
        "Check your current enrollment before trying again.",
    CreatorRewardText.history: "Reward history",
    CreatorRewardText.historyEmpty:
        "No creator rewards yet. Confirmed rewards will appear here.",
    CreatorRewardText.loadMore: "Load more rewards",
    CreatorRewardText.points: "{value} points",
    CreatorRewardText.metricViews: "Qualified views",
    CreatorRewardText.metricLikes: "Likes",
    CreatorRewardText.metricComments: "Comments",
    CreatorRewardText.metricShares: "Shares",
    CreatorRewardText.metricFollowers: "New accepted followers",
    CreatorRewardText.sourcePosts: "Posts",
    CreatorRewardText.sourceReels: "Reels",
    CreatorRewardText.sourceCreator: "Creator profile",
    CreatorRewardText.stateApplied: "Added to your points wallet",
    CreatorRewardText.stateBudget: "Waiting for the program daily limit",
    CreatorRewardText.statePending: "Awaiting verification",
    CreatorRewardText.stateExpired: "Eligibility expired",
    CreatorRewardText.stateRejected: "Not eligible",
    CreatorRewardText.stateReview: "Under review",
    CreatorRewardText.revision: "Program revision {value}",
    CreatorRewardText.published: "Published {value}",
    CreatorRewardText.minimumView: "Minimum qualifying view: {value}",
    CreatorRewardText.expiryDuration:
        "Points remain valid for {value} after earning",
    CreatorRewardText.dailyLimit: "Program daily maximum: {value} points",
    CreatorRewardText.dailyReset: "Daily limits reset at 05:30 IST (UTC day).",
    CreatorRewardText.conditions:
        "Only verified activity on currently published content after enrollment can qualify. Self-interactions and repeated accounts or devices do not add qualifying accounts. Existing daily reservations and other account/device limits may reduce available awards.",
    CreatorRewardText.threshold: "Required distinct accounts: {value}",
    CreatorRewardText.possibleAward: "Possible award: {value} points",
    CreatorRewardText.actors: "Verified accounts: {value}",
    CreatorRewardText.earnedAt: "Qualification recorded {value}",
    CreatorRewardText.acceptedFollows:
        "This program counts new accepted follows as subscriber conversions; they are not paid subscriptions.",
    CreatorRewardText.entryDescription:
        "Content rewards, current rules and point history",
    CreatorRewardText.day: "{value} day",
    CreatorRewardText.hour: "{value} hour",
    CreatorRewardText.minute: "{value} minute",
    CreatorRewardText.second: "{value} second",
  },
  'ta': {
    CreatorRewardText.title: "படைப்பாளர் வெகுமதிகள்",
    CreatorRewardText.headline: "படையுங்கள். இணையுங்கள். புள்ளிகள் பெறுங்கள்.",
    CreatorRewardText.intro:
        "தற்போதைய திட்டத்தின் கீழ் நீங்கள் வெளியிட்ட உள்ளடக்கத்தின் சரிபார்க்கப்பட்ட செயல்பாடுகளுக்குப் புள்ளிகள் கிடைக்கலாம். புள்ளிகள் பணப்பையில் உள்ள பணத்திலிருந்து வேறுபட்டவை.",
    CreatorRewardText.unavailable: "திட்டம் தற்போது கிடைக்கவில்லை",
    CreatorRewardText.enrolled: "நீங்கள் இணைந்துள்ளீர்கள்",
    CreatorRewardText.joinTitle: "படைப்பாளர் வெகுமதிகளில் இணையுங்கள்",
    CreatorRewardText.consentRequired:
        "புதிய வெகுமதிகளுக்குச் செல்லுபடியாகும் உள்நுழைவும் பகுப்பாய்வு அனுமதியும் தேவை. கணக்கு தனியுரிமையில் பகுப்பாய்வை நிர்வகிக்கலாம்.",
    CreatorRewardText.refreshRequired:
        "தகுதியைத் தொடர உங்கள் திட்டப் பதிவைப் புதுப்பிக்கவும்.",
    CreatorRewardText.verifyingDescription:
        "தகுதியான செயல்பாடுகளைச் சரிபார்த்த பிறகே புள்ளிகளைச் சேர்ப்போம்.",
    CreatorRewardText.joinDescription:
        "இணைந்த பிறகு நீங்கள் வெளியிட்ட உள்ளடக்கத்தின் தகுதியான செயல்பாடுகள் புள்ளிகளுக்காக மதிப்பாய்வு செய்யப்படும்.",
    CreatorRewardText.updating: "புதுப்பிக்கப்படுகிறது…",
    CreatorRewardText.refreshEnrollment: "திட்டப் பதிவைப் புதுப்பி",
    CreatorRewardText.leave: "திட்டத்திலிருந்து விலகு",
    CreatorRewardText.join: "திட்டத்தில் இணை",
    CreatorRewardText.eligibilityUnknown:
        "தகுதியை உறுதிசெய்ய முடியவில்லை. விவரங்களைப் புதுப்பிக்கவும்.",
    CreatorRewardText.loadFailed:
        "படைப்பாளர் வெகுமதிகளை ஏற்ற முடியவில்லை. மீண்டும் முயல்க.",
    CreatorRewardText.enrollmentUnknown:
        "மீண்டும் முயல்வதற்கு முன் உங்கள் தற்போதைய திட்டப் பதிவைச் சரிபார்க்கவும்.",
    CreatorRewardText.history: "வெகுமதி வரலாறு",
    CreatorRewardText.historyEmpty:
        "படைப்பாளர் வெகுமதிகள் இன்னும் இல்லை. உறுதிசெய்யப்பட்ட வெகுமதிகள் இங்கே தோன்றும்.",
    CreatorRewardText.loadMore: "மேலும் வெகுமதிகளை ஏற்று",
    CreatorRewardText.points: "{value} புள்ளிகள்",
    CreatorRewardText.metricViews: "தகுதியான பார்வைகள்",
    CreatorRewardText.metricLikes: "விருப்பங்கள்",
    CreatorRewardText.metricComments: "கருத்துகள்",
    CreatorRewardText.metricShares: "பகிர்வுகள்",
    CreatorRewardText.metricFollowers: "புதிதாக ஏற்கப்பட்ட பின்தொடர்பவர்கள்",
    CreatorRewardText.sourcePosts: "பதிவுகள்",
    CreatorRewardText.sourceReels: "ரீல்கள்",
    CreatorRewardText.sourceCreator: "படைப்பாளர் சுயவிவரம்",
    CreatorRewardText.stateApplied:
        "உங்கள் புள்ளிப் பணப்பையில் சேர்க்கப்பட்டது",
    CreatorRewardText.stateBudget:
        "திட்டத்தின் தினசரி வரம்புக்காகக் காத்திருக்கிறது",
    CreatorRewardText.statePending: "சரிபார்ப்புக்காகக் காத்திருக்கிறது",
    CreatorRewardText.stateExpired: "தகுதிக் காலம் முடிந்தது",
    CreatorRewardText.stateRejected: "தகுதி இல்லை",
    CreatorRewardText.stateReview: "மதிப்பாய்வில் உள்ளது",
    CreatorRewardText.revision: "திட்டத் திருத்தம் {value}",
    CreatorRewardText.published: "வெளியிடப்பட்டது {value}",
    CreatorRewardText.minimumView:
        "குறைந்தபட்சத் தகுதியான பார்வை நேரம்: {value}",
    CreatorRewardText.expiryDuration:
        "பெற்ற பிறகு புள்ளிகள் {value} வரை செல்லுபடியாகும்",
    CreatorRewardText.dailyLimit:
        "திட்டத்தின் தினசரி அதிகபட்சம்: {value} புள்ளிகள்",
    CreatorRewardText.dailyReset:
        "தினசரி வரம்பு காலை 05:30 IST-இல் புதுப்பிக்கப்படும் (UTC நாள்).",
    CreatorRewardText.conditions:
        "இணைந்த பிறகு தற்போது வெளியிடப்பட்ட உள்ளடக்கத்தில் சரிபார்க்கப்பட்ட செயல்பாடுகளே தகுதி பெறும். சொந்தச் செயல்பாடுகள், மீண்டும் வரும் கணக்குகள் அல்லது சாதனங்கள் கூடுதல் தகுதியான கணக்குகளாக எண்ணப்படாது. ஏற்கெனவே ஒதுக்கப்பட்ட தினசரி புள்ளிகளும் பிற கணக்கு/சாதன வரம்புகளும் கிடைக்கும் வெகுமதிகளைக் குறைக்கலாம்.",
    CreatorRewardText.threshold: "தேவையான தனித்த தகுதியான கணக்குகள்: {value}",
    CreatorRewardText.possibleAward:
        "கிடைக்கக்கூடிய வெகுமதி: {value} புள்ளிகள்",
    CreatorRewardText.actors: "சரிபார்க்கப்பட்ட கணக்குகள்: {value}",
    CreatorRewardText.earnedAt: "தகுதி பதிவான நேரம் {value}",
    CreatorRewardText.acceptedFollows:
        "இந்தத் திட்டம் புதிதாக ஏற்கப்பட்ட பின்தொடர்வுகளைச் சந்தாதாரர் மாற்றங்களாகக் கணக்கிடுகிறது; அவை கட்டணச் சந்தாக்கள் அல்ல.",
    CreatorRewardText.entryDescription:
        "உள்ளடக்க வெகுமதிகள், தற்போதைய விதிகள், புள்ளி வரலாறு",
    CreatorRewardText.day: "{value} நாள்",
    CreatorRewardText.hour: "{value} மணி நேரம்",
    CreatorRewardText.minute: "{value} நிமிடம்",
    CreatorRewardText.second: "{value} வினாடி",
  },
  'hi': {
    CreatorRewardText.title: "क्रिएटर पुरस्कार",
    CreatorRewardText.headline: "बनाएँ। जुड़ें। अंक पाएँ।",
    CreatorRewardText.intro:
        "मौजूदा कार्यक्रम के तहत आपके प्रकाशित कंटेंट पर सत्यापित गतिविधि से अंक मिल सकते हैं। अंक आपके वॉलेट के पैसों से अलग हैं।",
    CreatorRewardText.unavailable: "कार्यक्रम अभी उपलब्ध नहीं है",
    CreatorRewardText.enrolled: "आप कार्यक्रम में शामिल हैं",
    CreatorRewardText.joinTitle: "क्रिएटर पुरस्कारों में शामिल हों",
    CreatorRewardText.consentRequired:
        "नए पुरस्कारों के लिए मौजूदा साइन-इन और एनालिटिक्स की अनुमति चाहिए। अकाउंट की निजता में एनालिटिक्स प्रबंधित करें।",
    CreatorRewardText.refreshRequired:
        "पात्रता बनाए रखने के लिए अपना नामांकन ताज़ा करें।",
    CreatorRewardText.verifyingDescription:
        "पात्र गतिविधि सत्यापित होने के बाद ही अंक जोड़े जाते हैं।",
    CreatorRewardText.joinDescription:
        "शामिल होने पर आपके प्रकाशित कंटेंट की पात्र गतिविधि की अंकों के लिए समीक्षा की जा सकती है।",
    CreatorRewardText.updating: "अपडेट हो रहा है…",
    CreatorRewardText.refreshEnrollment: "नामांकन ताज़ा करें",
    CreatorRewardText.leave: "कार्यक्रम छोड़ें",
    CreatorRewardText.join: "कार्यक्रम में शामिल हों",
    CreatorRewardText.eligibilityUnknown:
        "पात्रता की पुष्टि नहीं हो सकी। विवरण ताज़ा करें।",
    CreatorRewardText.loadFailed:
        "क्रिएटर पुरस्कार लोड नहीं हो सके। फिर कोशिश करें।",
    CreatorRewardText.enrollmentUnknown:
        "फिर कोशिश करने से पहले अपना मौजूदा नामांकन जाँचें।",
    CreatorRewardText.history: "पुरस्कार इतिहास",
    CreatorRewardText.historyEmpty:
        "अभी कोई क्रिएटर पुरस्कार नहीं है। पुष्टि किए गए पुरस्कार यहाँ दिखेंगे।",
    CreatorRewardText.loadMore: "और पुरस्कार लोड करें",
    CreatorRewardText.points: "{value} अंक",
    CreatorRewardText.metricViews: "पात्र व्यू",
    CreatorRewardText.metricLikes: "लाइक",
    CreatorRewardText.metricComments: "टिप्पणियाँ",
    CreatorRewardText.metricShares: "शेयर",
    CreatorRewardText.metricFollowers: "नए स्वीकृत फ़ॉलोअर",
    CreatorRewardText.sourcePosts: "पोस्ट",
    CreatorRewardText.sourceReels: "रील",
    CreatorRewardText.sourceCreator: "क्रिएटर प्रोफ़ाइल",
    CreatorRewardText.stateApplied: "आपके अंक वॉलेट में जोड़ा गया",
    CreatorRewardText.stateBudget: "कार्यक्रम की दैनिक सीमा का इंतज़ार",
    CreatorRewardText.statePending: "सत्यापन का इंतज़ार",
    CreatorRewardText.stateExpired: "पात्रता की अवधि समाप्त",
    CreatorRewardText.stateRejected: "पात्र नहीं",
    CreatorRewardText.stateReview: "समीक्षा में",
    CreatorRewardText.revision: "कार्यक्रम संशोधन {value}",
    CreatorRewardText.published: "प्रकाशित {value}",
    CreatorRewardText.minimumView: "न्यूनतम पात्र देखने का समय: {value}",
    CreatorRewardText.expiryDuration:
        "अर्जित होने के बाद अंक {value} तक मान्य हैं",
    CreatorRewardText.dailyLimit: "कार्यक्रम की दैनिक अधिकतम सीमा: {value} अंक",
    CreatorRewardText.dailyReset:
        "दैनिक सीमा सुबह 05:30 IST पर रीसेट होती है (UTC दिन)।",
    CreatorRewardText.conditions:
        "नामांकन के बाद वर्तमान में प्रकाशित कंटेंट की सत्यापित गतिविधि ही पात्र हो सकती है। अपनी गतिविधि और दोहराए गए अकाउंट या डिवाइस अतिरिक्त पात्र अकाउंट नहीं जोड़ते। पहले से आरक्षित दैनिक अंक और अन्य अकाउंट/डिवाइस सीमाएँ उपलब्ध पुरस्कार घटा सकती हैं।",
    CreatorRewardText.threshold: "आवश्यक अलग-अलग पात्र अकाउंट: {value}",
    CreatorRewardText.possibleAward: "संभावित पुरस्कार: {value} अंक",
    CreatorRewardText.actors: "सत्यापित अकाउंट: {value}",
    CreatorRewardText.earnedAt: "पात्र गतिविधि दर्ज हुई {value}",
    CreatorRewardText.acceptedFollows:
        "यह कार्यक्रम नए स्वीकृत फ़ॉलो को सब्सक्राइबर रूपांतरण मानता है; ये भुगतान वाले सब्सक्रिप्शन नहीं हैं।",
    CreatorRewardText.entryDescription:
        "कंटेंट पुरस्कार, मौजूदा नियम और अंक इतिहास",
    CreatorRewardText.day: "{value} दिन",
    CreatorRewardText.hour: "{value} घंटा",
    CreatorRewardText.minute: "{value} मिनट",
    CreatorRewardText.second: "{value} सेकंड",
  },
  'te': {
    CreatorRewardText.title: "క్రియేటర్ రివార్డులు",
    CreatorRewardText.headline: "సృష్టించండి. కలవండి. పాయింట్లు పొందండి.",
    CreatorRewardText.intro:
        "ప్రస్తుత కార్యక్రమం ప్రకారం మీరు ప్రచురించిన కంటెంట్‌పై ధృవీకరించిన కార్యకలాపాలకు పాయింట్లు రావచ్చు. పాయింట్లు మీ వాలెట్‌లోని డబ్బుకు వేరు.",
    CreatorRewardText.unavailable: "కార్యక్రమం ప్రస్తుతం అందుబాటులో లేదు",
    CreatorRewardText.enrolled: "మీరు కార్యక్రమంలో చేరారు",
    CreatorRewardText.joinTitle: "క్రియేటర్ రివార్డుల్లో చేరండి",
    CreatorRewardText.consentRequired:
        "కొత్త రివార్డులకు ప్రస్తుత సైన్-ఇన్, అనలిటిక్స్ అనుమతి అవసరం. ఖాతా గోప్యతలో అనలిటిక్స్‌ను నిర్వహించండి.",
    CreatorRewardText.refreshRequired:
        "మీ అర్హత కొనసాగడానికి నమోదు వివరాలను తాజాపరచండి.",
    CreatorRewardText.verifyingDescription:
        "అర్హమైన కార్యకలాపాలను ధృవీకరించిన తర్వాతే పాయింట్లు జోడిస్తాం.",
    CreatorRewardText.joinDescription:
        "చేరిన తర్వాత మీరు ప్రచురించిన కంటెంట్‌పై అర్హమైన కార్యకలాపాలను పాయింట్ల కోసం సమీక్షించవచ్చు.",
    CreatorRewardText.updating: "అప్‌డేట్ చేస్తున్నాం…",
    CreatorRewardText.refreshEnrollment: "నమోదును తాజాపరచండి",
    CreatorRewardText.leave: "కార్యక్రమం నుంచి వైదొలగండి",
    CreatorRewardText.join: "కార్యక్రమంలో చేరండి",
    CreatorRewardText.eligibilityUnknown:
        "అర్హతను నిర్ధారించలేకపోయాం. వివరాలను తాజాపరచండి.",
    CreatorRewardText.loadFailed:
        "క్రియేటర్ రివార్డులను లోడ్ చేయలేకపోయాం. మళ్లీ ప్రయత్నించండి.",
    CreatorRewardText.enrollmentUnknown:
        "మళ్లీ ప్రయత్నించే ముందు మీ ప్రస్తుత నమోదును తనిఖీ చేయండి.",
    CreatorRewardText.history: "రివార్డుల చరిత్ర",
    CreatorRewardText.historyEmpty:
        "ఇంకా క్రియేటర్ రివార్డులు లేవు. నిర్ధారించిన రివార్డులు ఇక్కడ కనిపిస్తాయి.",
    CreatorRewardText.loadMore: "మరిన్ని రివార్డులు లోడ్ చేయండి",
    CreatorRewardText.points: "{value} పాయింట్లు",
    CreatorRewardText.metricViews: "అర్హమైన వీక్షణలు",
    CreatorRewardText.metricLikes: "లైక్‌లు",
    CreatorRewardText.metricComments: "వ్యాఖ్యలు",
    CreatorRewardText.metricShares: "షేర్‌లు",
    CreatorRewardText.metricFollowers: "కొత్తగా ఆమోదించిన ఫాలోవర్లు",
    CreatorRewardText.sourcePosts: "పోస్ట్‌లు",
    CreatorRewardText.sourceReels: "రీల్స్",
    CreatorRewardText.sourceCreator: "క్రియేటర్ ప్రొఫైల్",
    CreatorRewardText.stateApplied: "మీ పాయింట్ల వాలెట్‌కు జోడించబడింది",
    CreatorRewardText.stateBudget: "కార్యక్రమ రోజువారీ పరిమితి కోసం వేచి ఉంది",
    CreatorRewardText.statePending: "ధృవీకరణ కోసం వేచి ఉంది",
    CreatorRewardText.stateExpired: "అర్హత గడువు ముగిసింది",
    CreatorRewardText.stateRejected: "అర్హత లేదు",
    CreatorRewardText.stateReview: "సమీక్షలో ఉంది",
    CreatorRewardText.revision: "కార్యక్రమ సవరణ {value}",
    CreatorRewardText.published: "ప్రచురించిన సమయం {value}",
    CreatorRewardText.minimumView: "కనీస అర్హమైన వీక్షణ సమయం: {value}",
    CreatorRewardText.expiryDuration:
        "సంపాదించిన తర్వాత పాయింట్లు {value} వరకు చెల్లుతాయి",
    CreatorRewardText.dailyLimit:
        "కార్యక్రమ రోజువారీ గరిష్ఠం: {value} పాయింట్లు",
    CreatorRewardText.dailyReset:
        "రోజువారీ పరిమితులు ఉదయం 05:30 ISTకు రీసెట్ అవుతాయి (UTC రోజు).",
    CreatorRewardText.conditions:
        "నమోదు తర్వాత ప్రస్తుతం ప్రచురించిన కంటెంట్‌పై ధృవీకరించిన కార్యకలాపాలే అర్హం కావచ్చు. స్వీయ కార్యకలాపాలు, పునరావృత ఖాతాలు లేదా పరికరాలు అదనపు అర్హమైన ఖాతలుగా లెక్కించబడవు. ఇప్పటికే రిజర్వ్ చేసిన రోజువారీ పాయింట్లు, ఇతర ఖాతా/పరికర పరిమితులు అందుబాటులోని రివార్డులను తగ్గించవచ్చు.",
    CreatorRewardText.threshold: "అవసరమైన వేర్వేరు అర్హమైన ఖాతాలు: {value}",
    CreatorRewardText.possibleAward: "సాధ్యమైన రివార్డు: {value} పాయింట్లు",
    CreatorRewardText.actors: "ధృవీకరించిన ఖాతాలు: {value}",
    CreatorRewardText.earnedAt: "అర్హత నమోదైన సమయం {value}",
    CreatorRewardText.acceptedFollows:
        "ఈ కార్యక్రమం కొత్తగా ఆమోదించిన ఫాలోలను సబ్‌స్క్రైబర్ మార్పిడులుగా లెక్కిస్తుంది; అవి చెల్లింపు సబ్‌స్క్రిప్షన్లు కావు.",
    CreatorRewardText.entryDescription:
        "కంటెంట్ రివార్డులు, ప్రస్తుత నియమాలు, పాయింట్ల చరిత్ర",
    CreatorRewardText.day: "{value} రోజు",
    CreatorRewardText.hour: "{value} గంట",
    CreatorRewardText.minute: "{value} నిమిషం",
    CreatorRewardText.second: "{value} సెకను",
  },
  'kn': {
    CreatorRewardText.title: "ಕ್ರಿಯೇಟರ್ ಬಹುಮಾನಗಳು",
    CreatorRewardText.headline: "ರಚಿಸಿ. ಸಂಪರ್ಕಿಸಿ. ಅಂಕಗಳನ್ನು ಪಡೆಯಿರಿ.",
    CreatorRewardText.intro:
        "ಪ್ರಸ್ತುತ ಕಾರ್ಯಕ್ರಮದಡಿ ನೀವು ಪ್ರಕಟಿಸಿದ ವಿಷಯದ ಪರಿಶೀಲಿಸಿದ ಚಟುವಟಿಕೆಗಳಿಂದ ಅಂಕಗಳು ಸಿಗಬಹುದು. ಅಂಕಗಳು ನಿಮ್ಮ ವ್ಯಾಲೆಟ್‌ನ ಹಣದಿಂದ ಪ್ರತ್ಯೇಕವಾಗಿವೆ.",
    CreatorRewardText.unavailable: "ಕಾರ್ಯಕ್ರಮ ಈಗ ಲಭ್ಯವಿಲ್ಲ",
    CreatorRewardText.enrolled: "ನೀವು ನೋಂದಾಯಿಸಿಕೊಂಡಿದ್ದೀರಿ",
    CreatorRewardText.joinTitle: "ಕ್ರಿಯೇಟರ್ ಬಹುಮಾನಗಳಿಗೆ ಸೇರಿ",
    CreatorRewardText.consentRequired:
        "ಹೊಸ ಬಹುಮಾನಗಳಿಗೆ ಪ್ರಸ್ತುತ ಸೈನ್-ಇನ್ ಮತ್ತು ವಿಶ್ಲೇಷಣೆಯ ಅನುಮತಿ ಅಗತ್ಯ. ಖಾತೆ ಗೌಪ್ಯತೆಯಲ್ಲಿ ವಿಶ್ಲೇಷಣೆಯನ್ನು ನಿರ್ವಹಿಸಿ.",
    CreatorRewardText.refreshRequired:
        "ಅರ್ಹತೆಯನ್ನು ಮುಂದುವರಿಸಲು ನಿಮ್ಮ ನೋಂದಣಿಯನ್ನು ನವೀಕರಿಸಿ.",
    CreatorRewardText.verifyingDescription:
        "ಅರ್ಹ ಚಟುವಟಿಕೆಗಳನ್ನು ಪರಿಶೀಲಿಸಿದ ನಂತರವೇ ಅಂಕಗಳನ್ನು ಸೇರಿಸುತ್ತೇವೆ.",
    CreatorRewardText.joinDescription:
        "ಸೇರಿದ ನಂತರ ನಿಮ್ಮ ಪ್ರಕಟಿತ ವಿಷಯದ ಅರ್ಹ ಚಟುವಟಿಕೆಗಳನ್ನು ಅಂಕಗಳಿಗಾಗಿ ಪರಿಶೀಲಿಸಬಹುದು.",
    CreatorRewardText.updating: "ನವೀಕರಿಸಲಾಗುತ್ತಿದೆ…",
    CreatorRewardText.refreshEnrollment: "ನೋಂದಣಿಯನ್ನು ನವೀಕರಿಸಿ",
    CreatorRewardText.leave: "ಕಾರ್ಯಕ್ರಮದಿಂದ ಹೊರಬನ್ನಿ",
    CreatorRewardText.join: "ಕಾರ್ಯಕ್ರಮಕ್ಕೆ ಸೇರಿ",
    CreatorRewardText.eligibilityUnknown:
        "ಅರ್ಹತೆಯನ್ನು ದೃಢೀಕರಿಸಲಾಗಲಿಲ್ಲ. ವಿವರಗಳನ್ನು ನವೀಕರಿಸಿ.",
    CreatorRewardText.loadFailed:
        "ಕ್ರಿಯೇಟರ್ ಬಹುಮಾನಗಳನ್ನು ಲೋಡ್ ಮಾಡಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.",
    CreatorRewardText.enrollmentUnknown:
        "ಮತ್ತೆ ಪ್ರಯತ್ನಿಸುವ ಮೊದಲು ಪ್ರಸ್ತುತ ನೋಂದಣಿಯನ್ನು ಪರಿಶೀಲಿಸಿ.",
    CreatorRewardText.history: "ಬಹುಮಾನಗಳ ಇತಿಹಾಸ",
    CreatorRewardText.historyEmpty:
        "ಇನ್ನೂ ಕ್ರಿಯೇಟರ್ ಬಹುಮಾನಗಳಿಲ್ಲ. ದೃಢೀಕರಿಸಿದ ಬಹುಮಾನಗಳು ಇಲ್ಲಿ ಕಾಣಿಸುತ್ತವೆ.",
    CreatorRewardText.loadMore: "ಇನ್ನಷ್ಟು ಬಹುಮಾನಗಳನ್ನು ಲೋಡ್ ಮಾಡಿ",
    CreatorRewardText.points: "{value} ಅಂಕಗಳು",
    CreatorRewardText.metricViews: "ಅರ್ಹ ವೀಕ್ಷಣೆಗಳು",
    CreatorRewardText.metricLikes: "ಇಷ್ಟಗಳು",
    CreatorRewardText.metricComments: "ಕಾಮೆಂಟ್‌ಗಳು",
    CreatorRewardText.metricShares: "ಹಂಚಿಕೆಗಳು",
    CreatorRewardText.metricFollowers: "ಹೊಸದಾಗಿ ಸ್ವೀಕರಿಸಿದ ಅನುಯಾಯಿಗಳು",
    CreatorRewardText.sourcePosts: "ಪೋಸ್ಟ್‌ಗಳು",
    CreatorRewardText.sourceReels: "ರೀಲ್‌ಗಳು",
    CreatorRewardText.sourceCreator: "ಕ್ರಿಯೇಟರ್ ಪ್ರೊಫೈಲ್",
    CreatorRewardText.stateApplied: "ನಿಮ್ಮ ಅಂಕಗಳ ವ್ಯಾಲೆಟ್‌ಗೆ ಸೇರಿಸಲಾಗಿದೆ",
    CreatorRewardText.stateBudget: "ಕಾರ್ಯಕ್ರಮದ ದೈನಂದಿನ ಮಿತಿಗಾಗಿ ಕಾಯುತ್ತಿದೆ",
    CreatorRewardText.statePending: "ಪರಿಶೀಲನೆಗಾಗಿ ಕಾಯುತ್ತಿದೆ",
    CreatorRewardText.stateExpired: "ಅರ್ಹತೆಯ ಅವಧಿ ಮುಗಿದಿದೆ",
    CreatorRewardText.stateRejected: "ಅರ್ಹವಲ್ಲ",
    CreatorRewardText.stateReview: "ಪರಿಶೀಲನೆಯಲ್ಲಿದೆ",
    CreatorRewardText.revision: "ಕಾರ್ಯಕ್ರಮದ ಪರಿಷ್ಕರಣೆ {value}",
    CreatorRewardText.published: "ಪ್ರಕಟಿಸಿದ್ದು {value}",
    CreatorRewardText.minimumView: "ಕನಿಷ್ಠ ಅರ್ಹ ವೀಕ್ಷಣೆಯ ಸಮಯ: {value}",
    CreatorRewardText.expiryDuration: "ಗಳಿಸಿದ ನಂತರ ಅಂಕಗಳು {value} ವರೆಗೆ ಮಾನ್ಯ",
    CreatorRewardText.dailyLimit: "ಕಾರ್ಯಕ್ರಮದ ದೈನಂದಿನ ಗರಿಷ್ಠ: {value} ಅಂಕಗಳು",
    CreatorRewardText.dailyReset:
        "ದೈನಂದಿನ ಮಿತಿಗಳು ಬೆಳಗ್ಗೆ 05:30 ISTಕ್ಕೆ ಮರುಹೊಂದಿಸಲಾಗುತ್ತವೆ (UTC ದಿನ).",
    CreatorRewardText.conditions:
        "ನೋಂದಣಿಯ ನಂತರ ಪ್ರಸ್ತುತ ಪ್ರಕಟಿತ ವಿಷಯದ ಪರಿಶೀಲಿಸಿದ ಚಟುವಟಿಕೆಗಳು ಮಾತ್ರ ಅರ್ಹವಾಗಬಹುದು. ಸ್ವಂತ ಚಟುವಟಿಕೆಗಳು, ಮರುಕಳಿಸಿದ ಖಾತೆಗಳು ಅಥವಾ ಸಾಧನಗಳು ಹೆಚ್ಚುವರಿ ಅರ್ಹ ಖಾತೆಗಳಾಗಿ ಲೆಕ್ಕವಾಗುವುದಿಲ್ಲ. ಈಗಾಗಲೇ ಕಾಯ್ದಿರಿಸಿದ ದೈನಂದಿನ ಅಂಕಗಳು ಮತ್ತು ಇತರ ಖಾತೆ/ಸಾಧನ ಮಿತಿಗಳು ಲಭ್ಯ ಬಹುಮಾನಗಳನ್ನು ಕಡಿಮೆ ಮಾಡಬಹುದು.",
    CreatorRewardText.threshold: "ಅಗತ್ಯವಿರುವ ಪ್ರತ್ಯೇಕ ಅರ್ಹ ಖಾತೆಗಳು: {value}",
    CreatorRewardText.possibleAward: "ಸಂಭವನೀಯ ಬಹುಮಾನ: {value} ಅಂಕಗಳು",
    CreatorRewardText.actors: "ಪರಿಶೀಲಿಸಿದ ಖಾತೆಗಳು: {value}",
    CreatorRewardText.earnedAt: "ಅರ್ಹತೆ ದಾಖಲಾದ ಸಮಯ {value}",
    CreatorRewardText.acceptedFollows:
        "ಈ ಕಾರ್ಯಕ್ರಮ ಹೊಸದಾಗಿ ಸ್ವೀಕರಿಸಿದ ಅನುಸರಣೆಗಳನ್ನು ಚಂದಾದಾರರ ಪರಿವರ್ತನೆಗಳಾಗಿ ಎಣಿಸುತ್ತದೆ; ಅವು ಪಾವತಿಸಿದ ಚಂದಾದಾರಿಕೆಗಳಲ್ಲ.",
    CreatorRewardText.entryDescription:
        "ವಿಷಯದ ಬಹುಮಾನಗಳು, ಪ್ರಸ್ತುತ ನಿಯಮಗಳು ಮತ್ತು ಅಂಕಗಳ ಇತಿಹಾಸ",
    CreatorRewardText.day: "{value} ದಿನ",
    CreatorRewardText.hour: "{value} ಗಂಟೆ",
    CreatorRewardText.minute: "{value} ನಿಮಿಷ",
    CreatorRewardText.second: "{value} ಸೆಕೆಂಡ್",
  },
  'ml': {
    CreatorRewardText.title: "ക്രിയേറ്റർ റിവാർഡുകൾ",
    CreatorRewardText.headline: "സൃഷ്ടിക്കൂ. ബന്ധപ്പെടൂ. പോയിന്റുകൾ നേടൂ.",
    CreatorRewardText.intro:
        "നിലവിലെ പദ്ധതിപ്രകാരം നിങ്ങൾ പ്രസിദ്ധീകരിച്ച ഉള്ളടക്കത്തിലെ സ്ഥിരീകരിച്ച പ്രവർത്തനങ്ങൾക്ക് പോയിന്റുകൾ ലഭിക്കാം. പോയിന്റുകൾ നിങ്ങളുടെ വാലറ്റിലെ പണത്തിൽനിന്ന് വേറിട്ടതാണ്.",
    CreatorRewardText.unavailable: "പദ്ധതി ഇപ്പോൾ ലഭ്യമല്ല",
    CreatorRewardText.enrolled: "നിങ്ങൾ പദ്ധതിയിൽ ചേർന്നിട്ടുണ്ട്",
    CreatorRewardText.joinTitle: "ക്രിയേറ്റർ റിവാർഡുകളിൽ ചേരൂ",
    CreatorRewardText.consentRequired:
        "പുതിയ റിവാർഡുകൾക്ക് നിലവിലെ സൈൻ-ഇനും അനലിറ്റിക്സ് അനുമതിയും വേണം. അക്കൗണ്ട് സ്വകാര്യതയിൽ അനലിറ്റിക്സ് നിയന്ത്രിക്കാം.",
    CreatorRewardText.refreshRequired:
        "യോഗ്യത നിലനിർത്താൻ നിങ്ങളുടെ രജിസ്ട്രേഷൻ പുതുക്കൂ.",
    CreatorRewardText.verifyingDescription:
        "യോഗ്യമായ പ്രവർത്തനങ്ങൾ സ്ഥിരീകരിച്ചശേഷമാണ് പോയിന്റുകൾ ചേർക്കുന്നത്.",
    CreatorRewardText.joinDescription:
        "ചേർന്നശേഷം നിങ്ങളുടെ പ്രസിദ്ധീകരിച്ച ഉള്ളടക്കത്തിലെ യോഗ്യമായ പ്രവർത്തനങ്ങൾ പോയിന്റുകൾക്കായി പരിശോധിക്കാം.",
    CreatorRewardText.updating: "പുതുക്കുന്നു…",
    CreatorRewardText.refreshEnrollment: "രജിസ്ട്രേഷൻ പുതുക്കൂ",
    CreatorRewardText.leave: "പദ്ധതിയിൽനിന്ന് പുറത്തുകടക്കൂ",
    CreatorRewardText.join: "പദ്ധതിയിൽ ചേരൂ",
    CreatorRewardText.eligibilityUnknown:
        "യോഗ്യത ഉറപ്പാക്കാനായില്ല. വിവരങ്ങൾ പുതുക്കൂ.",
    CreatorRewardText.loadFailed:
        "ക്രിയേറ്റർ റിവാർഡുകൾ ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കൂ.",
    CreatorRewardText.enrollmentUnknown:
        "വീണ്ടും ശ്രമിക്കുന്നതിനുമുമ്പ് നിലവിലെ രജിസ്ട്രേഷൻ പരിശോധിക്കൂ.",
    CreatorRewardText.history: "റിവാർഡ് ചരിത്രം",
    CreatorRewardText.historyEmpty:
        "ഇതുവരെ ക്രിയേറ്റർ റിവാർഡുകളില്ല. സ്ഥിരീകരിച്ച റിവാർഡുകൾ ഇവിടെ കാണാം.",
    CreatorRewardText.loadMore: "കൂടുതൽ റിവാർഡുകൾ ലോഡ് ചെയ്യൂ",
    CreatorRewardText.points: "{value} പോയിന്റുകൾ",
    CreatorRewardText.metricViews: "യോഗ്യമായ കാഴ്ചകൾ",
    CreatorRewardText.metricLikes: "ലൈക്കുകൾ",
    CreatorRewardText.metricComments: "കമന്റുകൾ",
    CreatorRewardText.metricShares: "പങ്കിടലുകൾ",
    CreatorRewardText.metricFollowers: "പുതുതായി അംഗീകരിച്ച പിന്തുടരുന്നവർ",
    CreatorRewardText.sourcePosts: "പോസ്റ്റുകൾ",
    CreatorRewardText.sourceReels: "റീലുകൾ",
    CreatorRewardText.sourceCreator: "ക്രിയേറ്റർ പ്രൊഫൈൽ",
    CreatorRewardText.stateApplied: "നിങ്ങളുടെ പോയിന്റ് വാലറ്റിൽ ചേർത്തു",
    CreatorRewardText.stateBudget:
        "പദ്ധതിയുടെ ദൈനംദിന പരിധിക്കായി കാത്തിരിക്കുന്നു",
    CreatorRewardText.statePending: "സ്ഥിരീകരണത്തിനായി കാത്തിരിക്കുന്നു",
    CreatorRewardText.stateExpired: "യോഗ്യതയുടെ കാലാവധി കഴിഞ്ഞു",
    CreatorRewardText.stateRejected: "യോഗ്യതയില്ല",
    CreatorRewardText.stateReview: "പരിശോധനയിലാണ്",
    CreatorRewardText.revision: "പദ്ധതി പതിപ്പ് {value}",
    CreatorRewardText.published: "പ്രസിദ്ധീകരിച്ചത് {value}",
    CreatorRewardText.minimumView: "യോഗ്യമായ കാഴ്ചയുടെ കുറഞ്ഞ സമയം: {value}",
    CreatorRewardText.expiryDuration:
        "നേടിയശേഷം പോയിന്റുകൾ {value} വരെ സാധുവാണ്",
    CreatorRewardText.dailyLimit:
        "പദ്ധതിയുടെ ദൈനംദിന പരമാവധി: {value} പോയിന്റുകൾ",
    CreatorRewardText.dailyReset:
        "ദൈനംദിന പരിധികൾ രാവിലെ 05:30 IST-ന് പുനഃക്രമീകരിക്കും (UTC ദിവസം).",
    CreatorRewardText.conditions:
        "രജിസ്ട്രേഷനുശേഷം നിലവിൽ പ്രസിദ്ധീകരിച്ച ഉള്ളടക്കത്തിലെ സ്ഥിരീകരിച്ച പ്രവർത്തനങ്ങൾക്കുമാത്രമേ യോഗ്യത ലഭിക്കൂ. സ്വന്തം പ്രവർത്തനങ്ങളും ആവർത്തിക്കുന്ന അക്കൗണ്ടുകളോ ഉപകരണങ്ങളോ കൂടുതൽ യോഗ്യമായ അക്കൗണ്ടുകളായി കണക്കാക്കില്ല. നേരത്തെ മാറ്റിവച്ച ദൈനംദിന പോയിന്റുകളും മറ്റ് അക്കൗണ്ട്/ഉപകരണ പരിധികളും ലഭ്യമായ റിവാർഡുകൾ കുറച്ചേക്കാം.",
    CreatorRewardText.threshold:
        "ആവശ്യമായ വ്യത്യസ്ത യോഗ്യമായ അക്കൗണ്ടുകൾ: {value}",
    CreatorRewardText.possibleAward:
        "ലഭിച്ചേക്കാവുന്ന റിവാർഡ്: {value} പോയിന്റുകൾ",
    CreatorRewardText.actors: "സ്ഥിരീകരിച്ച അക്കൗണ്ടുകൾ: {value}",
    CreatorRewardText.earnedAt: "യോഗ്യത രേഖപ്പെടുത്തിയത് {value}",
    CreatorRewardText.acceptedFollows:
        "പുതുതായി അംഗീകരിച്ച പിന്തുടരലുകളെയാണ് ഈ പദ്ധതി സബ്സ്ക്രൈബർ പരിവർത്തനങ്ങളായി കണക്കാക്കുന്നത്; അവ പണം നൽകിയുള്ള സബ്സ്ക്രിപ്ഷനുകളല്ല.",
    CreatorRewardText.entryDescription:
        "ഉള്ളടക്ക റിവാർഡുകൾ, നിലവിലെ നിയമങ്ങൾ, പോയിന്റ് ചരിത്രം",
    CreatorRewardText.day: "{value} ദിവസം",
    CreatorRewardText.hour: "{value} മണിക്കൂർ",
    CreatorRewardText.minute: "{value} മിനിറ്റ്",
    CreatorRewardText.second: "{value} സെക്കൻഡ്",
  },
  'mr': {
    CreatorRewardText.title: "क्रिएटर बक्षिसे",
    CreatorRewardText.headline: "तयार करा. जोडा. गुण मिळवा.",
    CreatorRewardText.intro:
        "सध्याच्या कार्यक्रमानुसार तुमच्या प्रकाशित मजकुरावरील पडताळलेल्या कृतींमधून गुण मिळू शकतात. गुण तुमच्या वॉलेटमधील पैशांपेक्षा वेगळे आहेत.",
    CreatorRewardText.unavailable: "कार्यक्रम सध्या उपलब्ध नाही",
    CreatorRewardText.enrolled: "तुम्ही नोंदणी केली आहे",
    CreatorRewardText.joinTitle: "क्रिएटर बक्षिसांमध्ये सहभागी व्हा",
    CreatorRewardText.consentRequired:
        "नवीन बक्षिसांसाठी सध्याचे साइन-इन आणि विश्लेषणाची परवानगी आवश्यक आहे. खाते गोपनीयतेत विश्लेषण व्यवस्थापित करा.",
    CreatorRewardText.refreshRequired:
        "पात्रता कायम ठेवण्यासाठी तुमची नोंदणी अद्ययावत करा.",
    CreatorRewardText.verifyingDescription:
        "पात्र कृतींची पडताळणी केल्यानंतरच गुण जोडले जातात.",
    CreatorRewardText.joinDescription:
        "सहभागी झाल्यावर तुमच्या प्रकाशित मजकुरावरील पात्र कृतींचे गुणांसाठी पुनरावलोकन होऊ शकते.",
    CreatorRewardText.updating: "अद्ययावत करत आहे…",
    CreatorRewardText.refreshEnrollment: "नोंदणी अद्ययावत करा",
    CreatorRewardText.leave: "कार्यक्रम सोडा",
    CreatorRewardText.join: "कार्यक्रमात सहभागी व्हा",
    CreatorRewardText.eligibilityUnknown:
        "पात्रतेची पुष्टी करता आली नाही. तपशील अद्ययावत करा.",
    CreatorRewardText.loadFailed:
        "क्रिएटर बक्षिसे लोड करता आली नाहीत. पुन्हा प्रयत्न करा.",
    CreatorRewardText.enrollmentUnknown:
        "पुन्हा प्रयत्न करण्यापूर्वी सध्याची नोंदणी तपासा.",
    CreatorRewardText.history: "बक्षिसांचा इतिहास",
    CreatorRewardText.historyEmpty:
        "अद्याप क्रिएटर बक्षिसे नाहीत. पुष्टी झालेली बक्षिसे येथे दिसतील.",
    CreatorRewardText.loadMore: "आणखी बक्षिसे लोड करा",
    CreatorRewardText.points: "{value} गुण",
    CreatorRewardText.metricViews: "पात्र दृश्ये",
    CreatorRewardText.metricLikes: "पसंती",
    CreatorRewardText.metricComments: "टिप्पण्या",
    CreatorRewardText.metricShares: "शेअर",
    CreatorRewardText.metricFollowers: "नवीन स्वीकारलेले फॉलोअर्स",
    CreatorRewardText.sourcePosts: "पोस्ट",
    CreatorRewardText.sourceReels: "रील",
    CreatorRewardText.sourceCreator: "क्रिएटर प्रोफाइल",
    CreatorRewardText.stateApplied: "तुमच्या गुणांच्या वॉलेटमध्ये जोडले",
    CreatorRewardText.stateBudget: "कार्यक्रमाच्या दैनंदिन मर्यादेची प्रतीक्षा",
    CreatorRewardText.statePending: "पडताळणीची प्रतीक्षा",
    CreatorRewardText.stateExpired: "पात्रतेची मुदत संपली",
    CreatorRewardText.stateRejected: "पात्र नाही",
    CreatorRewardText.stateReview: "पुनरावलोकन सुरू आहे",
    CreatorRewardText.revision: "कार्यक्रम सुधारणा {value}",
    CreatorRewardText.published: "प्रकाशित {value}",
    CreatorRewardText.minimumView: "किमान पात्र पाहण्याचा वेळ: {value}",
    CreatorRewardText.expiryDuration:
        "मिळाल्यानंतर गुण {value} पर्यंत वैध असतात",
    CreatorRewardText.dailyLimit:
        "कार्यक्रमाची दैनंदिन कमाल मर्यादा: {value} गुण",
    CreatorRewardText.dailyReset:
        "दैनंदिन मर्यादा सकाळी 05:30 IST वाजता नव्याने सुरू होतात (UTC दिवस).",
    CreatorRewardText.conditions:
        "नोंदणीनंतर सध्या प्रकाशित असलेल्या मजकुरावरील पडताळलेल्या कृतीच पात्र ठरू शकतात. स्वतःच्या कृती आणि पुन्हा वापरलेली खाती किंवा उपकरणे अतिरिक्त पात्र खाती म्हणून मोजली जात नाहीत. आधीच राखीव ठेवलेले दैनंदिन गुण आणि इतर खाते/उपकरण मर्यादा उपलब्ध बक्षिसे कमी करू शकतात.",
    CreatorRewardText.threshold: "आवश्यक वेगवेगळी पात्र खाती: {value}",
    CreatorRewardText.possibleAward: "संभाव्य बक्षीस: {value} गुण",
    CreatorRewardText.actors: "पडताळलेली खाती: {value}",
    CreatorRewardText.earnedAt: "पात्रतेची नोंद {value}",
    CreatorRewardText.acceptedFollows:
        "हा कार्यक्रम नवीन स्वीकारलेल्या फॉलोना सदस्य रूपांतरण म्हणून मोजतो; ही सशुल्क सदस्यता नाही.",
    CreatorRewardText.entryDescription:
        "कंटेंट बक्षिसे, सध्याचे नियम आणि गुणांचा इतिहास",
    CreatorRewardText.day: "{value} दिवस",
    CreatorRewardText.hour: "{value} तास",
    CreatorRewardText.minute: "{value} मिनिट",
    CreatorRewardText.second: "{value} सेकंद",
  },
  'bn': {
    CreatorRewardText.title: "ক্রিয়েটর পুরস্কার",
    CreatorRewardText.headline: "তৈরি করুন। যুক্ত হোন। পয়েন্ট পান।",
    CreatorRewardText.intro:
        "বর্তমান কর্মসূচির অধীনে আপনার প্রকাশিত কনটেন্টে যাচাইকৃত কার্যকলাপের জন্য পয়েন্ট পাওয়া যেতে পারে। পয়েন্ট আপনার ওয়ালেটের টাকা থেকে আলাদা।",
    CreatorRewardText.unavailable: "কর্মসূচি এখন উপলব্ধ নয়",
    CreatorRewardText.enrolled: "আপনি কর্মসূচিতে যোগ দিয়েছেন",
    CreatorRewardText.joinTitle: "ক্রিয়েটর পুরস্কারে যোগ দিন",
    CreatorRewardText.consentRequired:
        "নতুন পুরস্কারের জন্য বর্তমান সাইন-ইন ও অ্যানালিটিক্সের অনুমতি প্রয়োজন। অ্যাকাউন্টের গোপনীয়তায় অ্যানালিটিক্স পরিচালনা করুন।",
    CreatorRewardText.refreshRequired:
        "যোগ্যতা বজায় রাখতে আপনার নিবন্ধন রিফ্রেশ করুন।",
    CreatorRewardText.verifyingDescription:
        "যোগ্য কার্যকলাপ যাচাই করার পরেই পয়েন্ট যোগ করা হয়।",
    CreatorRewardText.joinDescription:
        "যোগ দিলে আপনার প্রকাশিত কনটেন্টে যোগ্য কার্যকলাপ পয়েন্টের জন্য পর্যালোচনা করা যেতে পারে।",
    CreatorRewardText.updating: "আপডেট হচ্ছে…",
    CreatorRewardText.refreshEnrollment: "নিবন্ধন রিফ্রেশ করুন",
    CreatorRewardText.leave: "কর্মসূচি ছাড়ুন",
    CreatorRewardText.join: "কর্মসূচিতে যোগ দিন",
    CreatorRewardText.eligibilityUnknown:
        "যোগ্যতা নিশ্চিত করা যায়নি। তথ্য রিফ্রেশ করুন।",
    CreatorRewardText.loadFailed:
        "ক্রিয়েটর পুরস্কার লোড করা যায়নি। আবার চেষ্টা করুন।",
    CreatorRewardText.enrollmentUnknown:
        "আবার চেষ্টা করার আগে আপনার বর্তমান নিবন্ধন যাচাই করুন।",
    CreatorRewardText.history: "পুরস্কারের ইতিহাস",
    CreatorRewardText.historyEmpty:
        "এখনও কোনো ক্রিয়েটর পুরস্কার নেই। নিশ্চিত পুরস্কার এখানে দেখা যাবে।",
    CreatorRewardText.loadMore: "আরও পুরস্কার লোড করুন",
    CreatorRewardText.points: "{value} পয়েন্ট",
    CreatorRewardText.metricViews: "যোগ্য ভিউ",
    CreatorRewardText.metricLikes: "লাইক",
    CreatorRewardText.metricComments: "মন্তব্য",
    CreatorRewardText.metricShares: "শেয়ার",
    CreatorRewardText.metricFollowers: "নতুন গৃহীত অনুসরণকারী",
    CreatorRewardText.sourcePosts: "পোস্ট",
    CreatorRewardText.sourceReels: "রিল",
    CreatorRewardText.sourceCreator: "ক্রিয়েটর প্রোফাইল",
    CreatorRewardText.stateApplied: "আপনার পয়েন্ট ওয়ালেটে যোগ হয়েছে",
    CreatorRewardText.stateBudget: "কর্মসূচির দৈনিক সীমার জন্য অপেক্ষা করছে",
    CreatorRewardText.statePending: "যাচাইয়ের অপেক্ষায়",
    CreatorRewardText.stateExpired: "যোগ্যতার মেয়াদ শেষ",
    CreatorRewardText.stateRejected: "যোগ্য নয়",
    CreatorRewardText.stateReview: "পর্যালোচনাধীন",
    CreatorRewardText.revision: "কর্মসূচির সংশোধন {value}",
    CreatorRewardText.published: "প্রকাশিত {value}",
    CreatorRewardText.minimumView: "যোগ্য ভিউয়ের ন্যূনতম সময়: {value}",
    CreatorRewardText.expiryDuration:
        "অর্জনের পরে পয়েন্ট {value} পর্যন্ত বৈধ থাকে",
    CreatorRewardText.dailyLimit: "কর্মসূচির দৈনিক সর্বোচ্চ: {value} পয়েন্ট",
    CreatorRewardText.dailyReset:
        "দৈনিক সীমা সকাল 05:30 IST-এ পুনরায় শুরু হয় (UTC দিন)।",
    CreatorRewardText.conditions:
        "নিবন্ধনের পরে বর্তমানে প্রকাশিত কনটেন্টে যাচাইকৃত কার্যকলাপই যোগ্য হতে পারে। নিজের কার্যকলাপ এবং পুনরাবৃত্ত অ্যাকাউন্ট বা ডিভাইস অতিরিক্ত যোগ্য অ্যাকাউন্ট যোগ করে না। আগে সংরক্ষিত দৈনিক পয়েন্ট এবং অন্যান্য অ্যাকাউন্ট/ডিভাইসের সীমা উপলব্ধ পুরস্কার কমাতে পারে।",
    CreatorRewardText.threshold:
        "প্রয়োজনীয় স্বতন্ত্র যোগ্য অ্যাকাউন্ট: {value}",
    CreatorRewardText.possibleAward: "সম্ভাব্য পুরস্কার: {value} পয়েন্ট",
    CreatorRewardText.actors: "যাচাইকৃত অ্যাকাউন্ট: {value}",
    CreatorRewardText.earnedAt: "যোগ্যতা নথিভুক্ত {value}",
    CreatorRewardText.acceptedFollows:
        "এই কর্মসূচি নতুন গৃহীত অনুসরণকে সাবস্ক্রাইবার রূপান্তর হিসেবে গণনা করে; সেগুলি পেইড সাবস্ক্রিপশন নয়।",
    CreatorRewardText.entryDescription:
        "কনটেন্ট পুরস্কার, বর্তমান নিয়ম ও পয়েন্টের ইতিহাস",
    CreatorRewardText.day: "{value} দিন",
    CreatorRewardText.hour: "{value} ঘণ্টা",
    CreatorRewardText.minute: "{value} মিনিট",
    CreatorRewardText.second: "{value} সেকেন্ড",
  },
  'gu': {
    CreatorRewardText.title: "ક્રિએટર પુરસ્કારો",
    CreatorRewardText.headline: "બનાવો. જોડાઓ. પોઇન્ટ મેળવો.",
    CreatorRewardText.intro:
        "હાલના કાર્યક્રમ હેઠળ તમારા પ્રકાશિત કન્ટેન્ટની ચકાસેલી પ્રવૃત્તિ માટે પોઇન્ટ મળી શકે છે. પોઇન્ટ તમારા વૉલેટના પૈસાથી અલગ છે.",
    CreatorRewardText.unavailable: "કાર્યક્રમ હાલમાં ઉપલબ્ધ નથી",
    CreatorRewardText.enrolled: "તમે કાર્યક્રમમાં જોડાયા છો",
    CreatorRewardText.joinTitle: "ક્રિએટર પુરસ્કારોમાં જોડાઓ",
    CreatorRewardText.consentRequired:
        "નવા પુરસ્કારો માટે હાલનું સાઇન-ઇન અને એનાલિટિક્સની પરવાનગી જરૂરી છે. ખાતાની ગોપનીયતામાં એનાલિટિક્સ સંચાલિત કરો.",
    CreatorRewardText.refreshRequired: "પાત્રતા જાળવવા તમારી નોંધણી તાજી કરો.",
    CreatorRewardText.verifyingDescription:
        "પાત્ર પ્રવૃત્તિ ચકાસ્યા પછી જ પોઇન્ટ ઉમેરવામાં આવે છે.",
    CreatorRewardText.joinDescription:
        "જોડાયા પછી તમારા પ્રકાશિત કન્ટેન્ટની પાત્ર પ્રવૃત્તિની પોઇન્ટ માટે સમીક્ષા થઈ શકે છે.",
    CreatorRewardText.updating: "અપડેટ થઈ રહ્યું છે…",
    CreatorRewardText.refreshEnrollment: "નોંધણી તાજી કરો",
    CreatorRewardText.leave: "કાર્યક્રમ છોડો",
    CreatorRewardText.join: "કાર્યક્રમમાં જોડાઓ",
    CreatorRewardText.eligibilityUnknown:
        "પાત્રતાની પુષ્ટિ થઈ શકી નથી. વિગતો તાજી કરો.",
    CreatorRewardText.loadFailed:
        "ક્રિએટર પુરસ્કારો લોડ થઈ શક્યા નથી. ફરી પ્રયત્ન કરો.",
    CreatorRewardText.enrollmentUnknown:
        "ફરી પ્રયત્ન કરતાં પહેલાં તમારી હાલની નોંધણી તપાસો.",
    CreatorRewardText.history: "પુરસ્કાર ઇતિહાસ",
    CreatorRewardText.historyEmpty:
        "હજુ ક્રિએટર પુરસ્કારો નથી. પુષ્ટિ થયેલા પુરસ્કારો અહીં દેખાશે.",
    CreatorRewardText.loadMore: "વધુ પુરસ્કારો લોડ કરો",
    CreatorRewardText.points: "{value} પોઇન્ટ",
    CreatorRewardText.metricViews: "પાત્ર વ્યૂ",
    CreatorRewardText.metricLikes: "લાઇક",
    CreatorRewardText.metricComments: "ટિપ્પણીઓ",
    CreatorRewardText.metricShares: "શેર",
    CreatorRewardText.metricFollowers: "નવા સ્વીકૃત અનુયાયીઓ",
    CreatorRewardText.sourcePosts: "પોસ્ટ",
    CreatorRewardText.sourceReels: "રીલ",
    CreatorRewardText.sourceCreator: "ક્રિએટર પ્રોફાઇલ",
    CreatorRewardText.stateApplied: "તમારા પોઇન્ટ વૉલેટમાં ઉમેરાયા",
    CreatorRewardText.stateBudget: "કાર્યક્રમની દૈનિક મર્યાદાની રાહમાં",
    CreatorRewardText.statePending: "ચકાસણીની રાહમાં",
    CreatorRewardText.stateExpired: "પાત્રતાની મુદત પૂરી થઈ",
    CreatorRewardText.stateRejected: "પાત્ર નથી",
    CreatorRewardText.stateReview: "સમીક્ષા હેઠળ",
    CreatorRewardText.revision: "કાર્યક્રમ સુધારો {value}",
    CreatorRewardText.published: "પ્રકાશિત {value}",
    CreatorRewardText.minimumView: "પાત્ર વ્યૂ માટેનો ન્યૂનતમ સમય: {value}",
    CreatorRewardText.expiryDuration:
        "મેળવ્યા પછી પોઇન્ટ {value} સુધી માન્ય રહે છે",
    CreatorRewardText.dailyLimit:
        "કાર્યક્રમની દૈનિક મહત્તમ મર્યાદા: {value} પોઇન્ટ",
    CreatorRewardText.dailyReset:
        "દૈનિક મર્યાદા સવારે 05:30 ISTએ ફરી શરૂ થાય છે (UTC દિવસ).",
    CreatorRewardText.conditions:
        "નોંધણી પછી હાલમાં પ્રકાશિત કન્ટેન્ટ પરની ચકાસેલી પ્રવૃત્તિ જ પાત્ર બની શકે છે. પોતાની પ્રવૃત્તિ અને વારંવાર વપરાતા ખાતા કે ઉપકરણો વધારાના પાત્ર ખાતા તરીકે ગણાતા નથી. અગાઉ અનામત રાખેલા દૈનિક પોઇન્ટ અને અન્ય ખાતા/ઉપકરણની મર્યાદા ઉપલબ્ધ પુરસ્કારો ઘટાડી શકે છે.",
    CreatorRewardText.threshold: "જરૂરી અલગ પાત્ર ખાતા: {value}",
    CreatorRewardText.possibleAward: "સંભવિત પુરસ્કાર: {value} પોઇન્ટ",
    CreatorRewardText.actors: "ચકાસેલા ખાતા: {value}",
    CreatorRewardText.earnedAt: "પાત્રતા નોંધાઈ {value}",
    CreatorRewardText.acceptedFollows:
        "આ કાર્યક્રમ નવા સ્વીકૃત ફોલોને સબ્સ્ક્રાઇબર રૂપાંતરણ તરીકે ગણે છે; તે ચૂકવેલ સબ્સ્ક્રિપ્શન નથી.",
    CreatorRewardText.entryDescription:
        "કન્ટેન્ટ પુરસ્કારો, હાલના નિયમો અને પોઇન્ટ ઇતિહાસ",
    CreatorRewardText.day: "{value} દિવસ",
    CreatorRewardText.hour: "{value} કલાક",
    CreatorRewardText.minute: "{value} મિનિટ",
    CreatorRewardText.second: "{value} સેકન્ડ",
  },
};

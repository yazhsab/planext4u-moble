part of 'localization.dart';

enum CatalogLocationText {
  title,
  choose,
  change,
  instruction,
  empty,
  failed,
  more,
}

const _catalogLocationTranslations = <String, Map<CatalogLocationText, String>>{
  'en': {
    CatalogLocationText.title: 'Shopping location',
    CatalogLocationText.instruction:
        'Choose a saved delivery address to see products and services available there.',
    CatalogLocationText.empty:
        'No saved delivery addresses are available. Add an address in your address book and check again.',
    CatalogLocationText.failed:
        'Couldn’t check your shopping locations. Please try again.',
    CatalogLocationText.choose: 'Choose saved address',
    CatalogLocationText.change: 'Change address',
    CatalogLocationText.more: 'More addresses',
  },
  'ta': {
    CatalogLocationText.title: 'பொருட்கள் வாங்கும் இடம்',
    CatalogLocationText.instruction:
        'அங்கு கிடைக்கும் பொருட்கள் மற்றும் சேவைகளைப் பார்க்க சேமித்த விநியோக முகவரியைத் தேர்ந்தெடுக்கவும்.',
    CatalogLocationText.empty:
        'சேமித்த விநியோக முகவரிகள் இல்லை. முகவரிப் புத்தகத்தில் முகவரியைச் சேர்த்து மீண்டும் பார்க்கவும்.',
    CatalogLocationText.failed:
        'பொருட்கள் வாங்கும் இடங்களைச் சரிபார்க்க முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
    CatalogLocationText.choose: 'சேமித்த முகவரியைத் தேர்ந்தெடு',
    CatalogLocationText.change: 'முகவரியை மாற்று',
    CatalogLocationText.more: 'மேலும் முகவரிகள்',
  },
  'hi': {
    CatalogLocationText.title: 'खरीदारी का स्थान',
    CatalogLocationText.instruction:
        'वहाँ उपलब्ध उत्पाद और सेवाएँ देखने के लिए सहेजा हुआ डिलीवरी पता चुनें।',
    CatalogLocationText.empty:
        'सहेजे हुए डिलीवरी पते उपलब्ध नहीं हैं। पता पुस्तिका में पता जोड़कर फिर देखें।',
    CatalogLocationText.failed:
        'खरीदारी के स्थान जाँचे नहीं जा सके। फिर कोशिश करें।',
    CatalogLocationText.choose: 'सहेजा हुआ पता चुनें',
    CatalogLocationText.change: 'पता बदलें',
    CatalogLocationText.more: 'और पते',
  },
  'te': {
    CatalogLocationText.title: 'షాపింగ్ స్థానం',
    CatalogLocationText.instruction:
        'అక్కడ అందుబాటులో ఉన్న ఉత్పత్తులు, సేవలను చూడటానికి సేవ్ చేసిన డెలివరీ చిరునామాను ఎంచుకోండి.',
    CatalogLocationText.empty:
        'సేవ్ చేసిన డెలివరీ చిరునామాలు లేవు. చిరునామా పుస్తకంలో చిరునామాను జోడించి మళ్లీ చూడండి.',
    CatalogLocationText.failed:
        'షాపింగ్ స్థానాలను తనిఖీ చేయలేకపోయాము. మళ్లీ ప్రయత్నించండి.',
    CatalogLocationText.choose: 'సేవ్ చేసిన చిరునామాను ఎంచుకోండి',
    CatalogLocationText.change: 'చిరునామాను మార్చండి',
    CatalogLocationText.more: 'మరిన్ని చిరునామాలు',
  },
  'kn': {
    CatalogLocationText.title: 'ಖರೀದಿಯ ಸ್ಥಳ',
    CatalogLocationText.instruction:
        'ಅಲ್ಲಿ ಲಭ್ಯವಿರುವ ಉತ್ಪನ್ನಗಳು ಮತ್ತು ಸೇವೆಗಳನ್ನು ನೋಡಲು ಉಳಿಸಿದ ವಿತರಣಾ ವಿಳಾಸ ಆಯ್ಕೆಮಾಡಿ.',
    CatalogLocationText.empty:
        'ಉಳಿಸಿದ ವಿತರಣಾ ವಿಳಾಸಗಳು ಲಭ್ಯವಿಲ್ಲ. ವಿಳಾಸ ಪುಸ್ತಕದಲ್ಲಿ ವಿಳಾಸ ಸೇರಿಸಿ ಮತ್ತೆ ಪರಿಶೀಲಿಸಿ.',
    CatalogLocationText.failed:
        'ಖರೀದಿಯ ಸ್ಥಳಗಳನ್ನು ಪರಿಶೀಲಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.',
    CatalogLocationText.choose: 'ಉಳಿಸಿದ ವಿಳಾಸ ಆಯ್ಕೆಮಾಡಿ',
    CatalogLocationText.change: 'ವಿಳಾಸ ಬದಲಿಸಿ',
    CatalogLocationText.more: 'ಇನ್ನಷ್ಟು ವಿಳಾಸಗಳು',
  },
  'ml': {
    CatalogLocationText.title: 'ഷോപ്പിംഗ് സ്ഥലം',
    CatalogLocationText.instruction:
        'അവിടെ ലഭ്യമായ ഉൽപ്പന്നങ്ങളും സേവനങ്ങളും കാണാൻ സൂക്ഷിച്ച വിതരണ വിലാസം തിരഞ്ഞെടുക്കുക.',
    CatalogLocationText.empty:
        'സൂക്ഷിച്ച വിതരണ വിലാസങ്ങൾ ലഭ്യമല്ല. വിലാസപുസ്തകത്തിൽ വിലാസം ചേർത്ത് വീണ്ടും പരിശോധിക്കുക.',
    CatalogLocationText.failed:
        'ഷോപ്പിംഗ് സ്ഥലങ്ങൾ പരിശോധിക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
    CatalogLocationText.choose: 'സൂക്ഷിച്ച വിലാസം തിരഞ്ഞെടുക്കുക',
    CatalogLocationText.change: 'വിലാസം മാറ്റുക',
    CatalogLocationText.more: 'കൂടുതൽ വിലാസങ്ങൾ',
  },
  'mr': {
    CatalogLocationText.title: 'खरेदीचे ठिकाण',
    CatalogLocationText.instruction:
        'तेथे उपलब्ध उत्पादने आणि सेवा पाहण्यासाठी जतन केलेला वितरण पत्ता निवडा.',
    CatalogLocationText.empty:
        'जतन केलेले वितरण पत्ते उपलब्ध नाहीत. पत्ता पुस्तिकेत पत्ता जोडा आणि पुन्हा तपासा.',
    CatalogLocationText.failed:
        'खरेदीची ठिकाणे तपासता आली नाहीत. पुन्हा प्रयत्न करा.',
    CatalogLocationText.choose: 'जतन केलेला पत्ता निवडा',
    CatalogLocationText.change: 'पत्ता बदला',
    CatalogLocationText.more: 'आणखी पत्ते',
  },
  'bn': {
    CatalogLocationText.title: 'কেনাকাটার স্থান',
    CatalogLocationText.instruction:
        'সেখানে উপলব্ধ পণ্য ও পরিষেবা দেখতে সংরক্ষিত ডেলিভারি ঠিকানা বেছে নিন।',
    CatalogLocationText.empty:
        'সংরক্ষিত ডেলিভারি ঠিকানা নেই। ঠিকানা বইয়ে ঠিকানা যোগ করে আবার দেখুন।',
    CatalogLocationText.failed:
        'কেনাকাটার স্থান যাচাই করা যায়নি। আবার চেষ্টা করুন।',
    CatalogLocationText.choose: 'সংরক্ষিত ঠিকানা বেছে নিন',
    CatalogLocationText.change: 'ঠিকানা বদলান',
    CatalogLocationText.more: 'আরও ঠিকানা',
  },
  'gu': {
    CatalogLocationText.title: 'ખરીદીનું સ્થળ',
    CatalogLocationText.instruction:
        'ત્યાં ઉપલબ્ધ ઉત્પાદનો અને સેવાઓ જોવા માટે સાચવેલું ડિલિવરી સરનામું પસંદ કરો.',
    CatalogLocationText.empty:
        'સાચવેલાં ડિલિવરી સરનામાં ઉપલબ્ધ નથી. સરનામાંની યાદીમાં સરનામું ઉમેરો અને ફરી તપાસો.',
    CatalogLocationText.failed:
        'ખરીદીનાં સ્થળો તપાસી શકાયાં નથી. ફરી પ્રયાસ કરો.',
    CatalogLocationText.choose: 'સાચવેલું સરનામું પસંદ કરો',
    CatalogLocationText.change: 'સરનામું બદલો',
    CatalogLocationText.more: 'વધુ સરનામાં',
  },
};

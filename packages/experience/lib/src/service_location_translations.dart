part of 'localization.dart';

enum ServiceLocationText {
  title,
  choose,
  change,
  instruction,
  empty,
  failed,
  more,
}

const _serviceLocationTranslations = <String, Map<ServiceLocationText, String>>{
  'en': {
    ServiceLocationText.title: 'Service location',
    ServiceLocationText.choose: 'Choose saved address',
    ServiceLocationText.change: 'Change address',
    ServiceLocationText.instruction:
        'Choose where you need the service to see available professionals.',
    ServiceLocationText.empty:
        'No saved addresses are available for services. Add an address in your address book and check again.',
    ServiceLocationText.failed:
        'Couldn’t check your service locations. Please try again.',
    ServiceLocationText.more: 'More addresses',
  },
  'ta': {
    ServiceLocationText.title: 'சேவை இடம்',
    ServiceLocationText.choose: 'சேமித்த முகவரியைத் தேர்ந்தெடு',
    ServiceLocationText.change: 'முகவரியை மாற்று',
    ServiceLocationText.instruction:
        'கிடைக்கும் நிபுணர்களைப் பார்க்க சேவை தேவைப்படும் இடத்தைத் தேர்ந்தெடுக்கவும்.',
    ServiceLocationText.empty:
        'சேவைக்கான சேமித்த முகவரிகள் இல்லை. முகவரிப் புத்தகத்தில் முகவரியைச் சேர்த்து மீண்டும் பார்க்கவும்.',
    ServiceLocationText.failed:
        'சேவை இடங்களைச் சரிபார்க்க முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
    ServiceLocationText.more: 'மேலும் முகவரிகள்',
  },
  'hi': {
    ServiceLocationText.title: 'सेवा का स्थान',
    ServiceLocationText.choose: 'सहेजा हुआ पता चुनें',
    ServiceLocationText.change: 'पता बदलें',
    ServiceLocationText.instruction:
        'उपलब्ध पेशेवरों को देखने के लिए सेवा का स्थान चुनें।',
    ServiceLocationText.empty:
        'सेवा के लिए सहेजा हुआ पता उपलब्ध नहीं है। पता पुस्तिका में पता जोड़कर फिर देखें।',
    ServiceLocationText.failed:
        'सेवा के स्थान जाँचे नहीं जा सके। फिर कोशिश करें।',
    ServiceLocationText.more: 'और पते',
  },
  'te': {
    ServiceLocationText.title: 'సేవ స్థానం',
    ServiceLocationText.choose: 'సేవ్ చేసిన చిరునామాను ఎంచుకోండి',
    ServiceLocationText.change: 'చిరునామాను మార్చండి',
    ServiceLocationText.instruction:
        'అందుబాటులో ఉన్న నిపుణులను చూడటానికి సేవ కావాల్సిన స్థలాన్ని ఎంచుకోండి.',
    ServiceLocationText.empty:
        'సేవలకు సేవ్ చేసిన చిరునామాలు అందుబాటులో లేవు. చిరునామా పుస్తకంలో చిరునామాను జోడించి మళ్లీ చూడండి.',
    ServiceLocationText.failed:
        'సేవ స్థానాలను తనిఖీ చేయలేకపోయాము. మళ్లీ ప్రయత్నించండి.',
    ServiceLocationText.more: 'మరిన్ని చిరునామాలు',
  },
  'kn': {
    ServiceLocationText.title: 'ಸೇವೆಯ ಸ್ಥಳ',
    ServiceLocationText.choose: 'ಉಳಿಸಿದ ವಿಳಾಸ ಆಯ್ಕೆಮಾಡಿ',
    ServiceLocationText.change: 'ವಿಳಾಸ ಬದಲಿಸಿ',
    ServiceLocationText.instruction:
        'ಲಭ್ಯವಿರುವ ವೃತ್ತಿಪರರನ್ನು ನೋಡಲು ಸೇವೆ ಬೇಕಾದ ಸ್ಥಳ ಆಯ್ಕೆಮಾಡಿ.',
    ServiceLocationText.empty:
        'ಸೇವೆಗಳಿಗೆ ಉಳಿಸಿದ ವಿಳಾಸಗಳು ಲಭ್ಯವಿಲ್ಲ. ವಿಳಾಸ ಪುಸ್ತಕದಲ್ಲಿ ವಿಳಾಸ ಸೇರಿಸಿ ಮತ್ತೆ ಪರಿಶೀಲಿಸಿ.',
    ServiceLocationText.failed:
        'ಸೇವೆಯ ಸ್ಥಳಗಳನ್ನು ಪರಿಶೀಲಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.',
    ServiceLocationText.more: 'ಇನ್ನಷ್ಟು ವಿಳಾಸಗಳು',
  },
  'ml': {
    ServiceLocationText.title: 'സേവന സ്ഥലം',
    ServiceLocationText.choose: 'സൂക്ഷിച്ച വിലാസം തിരഞ്ഞെടുക്കുക',
    ServiceLocationText.change: 'വിലാസം മാറ്റുക',
    ServiceLocationText.instruction:
        'ലഭ്യമായ വിദഗ്ധരെ കാണാൻ സേവനം വേണ്ട സ്ഥലം തിരഞ്ഞെടുക്കുക.',
    ServiceLocationText.empty:
        'സേവനങ്ങൾക്ക് സൂക്ഷിച്ച വിലാസങ്ങൾ ലഭ്യമല്ല. വിലാസപുസ്തകത്തിൽ വിലാസം ചേർത്ത് വീണ്ടും പരിശോധിക്കുക.',
    ServiceLocationText.failed:
        'സേവന സ്ഥലങ്ങൾ പരിശോധിക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
    ServiceLocationText.more: 'കൂടുതൽ വിലാസങ്ങൾ',
  },
  'mr': {
    ServiceLocationText.title: 'सेवेचे ठिकाण',
    ServiceLocationText.choose: 'जतन केलेला पत्ता निवडा',
    ServiceLocationText.change: 'पत्ता बदला',
    ServiceLocationText.instruction:
        'उपलब्ध व्यावसायिक पाहण्यासाठी सेवा हवी असलेले ठिकाण निवडा.',
    ServiceLocationText.empty:
        'सेवांसाठी जतन केलेले पत्ते उपलब्ध नाहीत. पत्ता पुस्तिकेत पत्ता जोडा आणि पुन्हा तपासा.',
    ServiceLocationText.failed:
        'सेवेची ठिकाणे तपासता आली नाहीत. पुन्हा प्रयत्न करा.',
    ServiceLocationText.more: 'आणखी पत्ते',
  },
  'bn': {
    ServiceLocationText.title: 'পরিষেবার স্থান',
    ServiceLocationText.choose: 'সংরক্ষিত ঠিকানা বেছে নিন',
    ServiceLocationText.change: 'ঠিকানা বদলান',
    ServiceLocationText.instruction:
        'উপলব্ধ পেশাদারদের দেখতে কোথায় পরিষেবা প্রয়োজন তা বেছে নিন।',
    ServiceLocationText.empty:
        'পরিষেবার জন্য সংরক্ষিত ঠিকানা নেই। ঠিকানা বইতে ঠিকানা যোগ করে আবার দেখুন।',
    ServiceLocationText.failed:
        'পরিষেবার স্থান যাচাই করা যায়নি। আবার চেষ্টা করুন।',
    ServiceLocationText.more: 'আরও ঠিকানা',
  },
  'gu': {
    ServiceLocationText.title: 'સેવાનું સ્થળ',
    ServiceLocationText.choose: 'સાચવેલું સરનામું પસંદ કરો',
    ServiceLocationText.change: 'સરનામું બદલો',
    ServiceLocationText.instruction:
        'ઉપલબ્ધ વ્યાવસાયિકોને જોવા માટે સેવા જરૂરી હોય તે સ્થળ પસંદ કરો.',
    ServiceLocationText.empty:
        'સેવાઓ માટે સાચવેલાં સરનામાં ઉપલબ્ધ નથી. સરનામા પુસ્તિકામાં સરનામું ઉમેરી ફરી તપાસો.',
    ServiceLocationText.failed:
        'સેવાનાં સ્થળો તપાસી શકાયાં નથી. ફરી પ્રયાસ કરો.',
    ServiceLocationText.more: 'વધુ સરનામાં',
  },
};

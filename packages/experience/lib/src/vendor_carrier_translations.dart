part of 'localization.dart';

enum VendorCarrierText {
  title,
  awaitingApproval,
  ready,
  bound,
  expires,
  confirm,
  unavailable,
}

const _vendorCarrierTranslations = <String, Map<VendorCarrierText, String>>{
  'en': {
    VendorCarrierText.title: 'Carrier shipping',
    VendorCarrierText.awaitingApproval:
        'Awaiting carrier approval for this order.',
    VendorCarrierText.ready:
        'Carrier approved. Confirm when this order is ready for handoff.',
    VendorCarrierText.bound: 'Carrier handoff confirmed.',
    VendorCarrierText.expires: 'Approval expires',
    VendorCarrierText.confirm: 'Confirm handoff',
    VendorCarrierText.unavailable:
        'Refresh to check the carrier handoff status.',
  },
  'ta': {
    VendorCarrierText.title: 'சரக்கு அனுப்புதல்',
    VendorCarrierText.awaitingApproval:
        'இந்த ஆர்டருக்கான சரக்கு அனுப்பும் ஒப்புதல் நிலுவையில் உள்ளது.',
    VendorCarrierText.ready:
        'சரக்கு அனுப்ப ஒப்புதல் கிடைத்துள்ளது. ஆர்டர் ஒப்படைக்கத் தயாரானதும் உறுதிப்படுத்தவும்.',
    VendorCarrierText.bound: 'சரக்கு ஒப்படைப்பு உறுதிப்படுத்தப்பட்டது.',
    VendorCarrierText.expires: 'ஒப்புதல் காலாவதியாகும் நேரம்',
    VendorCarrierText.confirm: 'ஒப்படைப்பை உறுதிப்படுத்து',
    VendorCarrierText.unavailable:
        'சரக்கு ஒப்படைப்பு நிலையைச் சரிபார்க்கப் புதுப்பிக்கவும்.',
  },
  'hi': {
    VendorCarrierText.title: 'कूरियर शिपिंग',
    VendorCarrierText.awaitingApproval:
        'इस ऑर्डर के लिए कूरियर की मंज़ूरी बाकी है।',
    VendorCarrierText.ready:
        'कूरियर को मंज़ूरी मिल गई है। ऑर्डर सौंपने के लिए तैयार होने पर पुष्टि करें।',
    VendorCarrierText.bound: 'कूरियर को सौंपने की पुष्टि हो गई।',
    VendorCarrierText.expires: 'मंज़ूरी की समय-सीमा',
    VendorCarrierText.confirm: 'हस्तांतरण की पुष्टि करें',
    VendorCarrierText.unavailable:
        'हस्तांतरण की स्थिति देखने के लिए रीफ़्रेश करें।',
  },
  'te': {
    VendorCarrierText.title: 'కొరియర్ షిప్పింగ్',
    VendorCarrierText.awaitingApproval:
        'ఈ ఆర్డర్‌కు కొరియర్ ఆమోదం పెండింగ్‌లో ఉంది.',
    VendorCarrierText.ready:
        'కొరియర్‌కు ఆమోదం లభించింది. ఆర్డర్ అప్పగించడానికి సిద్ధంగా ఉన్నప్పుడు నిర్ధారించండి.',
    VendorCarrierText.bound: 'కొరియర్‌కు అప్పగింత నిర్ధారించబడింది.',
    VendorCarrierText.expires: 'ఆమోదం ముగిసే సమయం',
    VendorCarrierText.confirm: 'అప్పగింతను నిర్ధారించండి',
    VendorCarrierText.unavailable:
        'అప్పగింత స్థితిని చూడటానికి రిఫ్రెష్ చేయండి.',
  },
  'kn': {
    VendorCarrierText.title: 'ಕೊರಿಯರ್ ಸಾಗಣೆ',
    VendorCarrierText.awaitingApproval: 'ಈ ಆದೇಶದ ಕೊರಿಯರ್ ಅನುಮೋದನೆ ಬಾಕಿಯಿದೆ.',
    VendorCarrierText.ready:
        'ಕೊರಿಯರ್‌ಗೆ ಅನುಮೋದನೆ ದೊರೆತಿದೆ. ಆದೇಶ ಹಸ್ತಾಂತರಕ್ಕೆ ಸಿದ್ಧವಾದಾಗ ದೃಢೀಕರಿಸಿ.',
    VendorCarrierText.bound: 'ಕೊರಿಯರ್ ಹಸ್ತಾಂತರ ದೃಢಪಟ್ಟಿದೆ.',
    VendorCarrierText.expires: 'ಅನುಮೋದನೆಯ ಅವಧಿ ಮುಗಿಯುವ ಸಮಯ',
    VendorCarrierText.confirm: 'ಹಸ್ತಾಂತರ ದೃಢೀಕರಿಸಿ',
    VendorCarrierText.unavailable: 'ಹಸ್ತಾಂತರದ ಸ್ಥಿತಿ ನೋಡಲು ಪುನಃ ಲೋಡ್ ಮಾಡಿ.',
  },
  'ml': {
    VendorCarrierText.title: 'കൊറിയർ ഷിപ്പിംഗ്',
    VendorCarrierText.awaitingApproval:
        'ഈ ഓർഡറിനുള്ള കൊറിയർ അനുമതി ലഭിക്കാനുണ്ട്.',
    VendorCarrierText.ready:
        'കൊറിയറിന് അനുമതി ലഭിച്ചു. ഓർഡർ കൈമാറാൻ തയ്യാറാകുമ്പോൾ സ്ഥിരീകരിക്കുക.',
    VendorCarrierText.bound: 'കൊറിയർ കൈമാറ്റം സ്ഥിരീകരിച്ചു.',
    VendorCarrierText.expires: 'അനുമതി അവസാനിക്കുന്ന സമയം',
    VendorCarrierText.confirm: 'കൈമാറ്റം സ്ഥിരീകരിക്കുക',
    VendorCarrierText.unavailable: 'കൈമാറ്റ നില പരിശോധിക്കാൻ പുതുക്കുക.',
  },
  'mr': {
    VendorCarrierText.title: 'कुरिअर शिपिंग',
    VendorCarrierText.awaitingApproval:
        'या ऑर्डरसाठी कुरिअरची मंजुरी बाकी आहे.',
    VendorCarrierText.ready:
        'कुरिअरला मंजुरी मिळाली आहे. ऑर्डर सुपूर्द करण्यासाठी तयार झाल्यावर पुष्टी करा.',
    VendorCarrierText.bound: 'कुरिअरकडे सुपूर्द करण्याची पुष्टी झाली.',
    VendorCarrierText.expires: 'मंजुरीची मुदत',
    VendorCarrierText.confirm: 'सुपूर्दगीची पुष्टी करा',
    VendorCarrierText.unavailable:
        'सुपूर्दगीची स्थिती पाहण्यासाठी रिफ्रेश करा.',
  },
  'bn': {
    VendorCarrierText.title: 'কুরিয়ার শিপিং',
    VendorCarrierText.awaitingApproval:
        'এই অর্ডারের কুরিয়ার অনুমোদন বাকি আছে।',
    VendorCarrierText.ready:
        'কুরিয়ার অনুমোদিত। অর্ডার হস্তান্তরের জন্য প্রস্তুত হলে নিশ্চিত করুন।',
    VendorCarrierText.bound: 'কুরিয়ারে হস্তান্তর নিশ্চিত হয়েছে।',
    VendorCarrierText.expires: 'অনুমোদনের মেয়াদ শেষ',
    VendorCarrierText.confirm: 'হস্তান্তর নিশ্চিত করুন',
    VendorCarrierText.unavailable: 'হস্তান্তরের অবস্থা দেখতে রিফ্রেশ করুন।',
  },
  'gu': {
    VendorCarrierText.title: 'કુરિયર શિપિંગ',
    VendorCarrierText.awaitingApproval: 'આ ઓર્ડર માટે કુરિયરની મંજૂરી બાકી છે.',
    VendorCarrierText.ready:
        'કુરિયરને મંજૂરી મળી છે. ઓર્ડર સોંપવા તૈયાર થાય ત્યારે પુષ્ટિ કરો.',
    VendorCarrierText.bound: 'કુરિયરને સોંપવાની પુષ્ટિ થઈ ગઈ છે.',
    VendorCarrierText.expires: 'મંજૂરીની સમયમર્યાદા',
    VendorCarrierText.confirm: 'સોંપણીની પુષ્ટિ કરો',
    VendorCarrierText.unavailable: 'સોંપણીની સ્થિતિ જોવા રિફ્રેશ કરો.',
  },
};

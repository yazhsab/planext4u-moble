part of 'localization.dart';

enum CheckoutDeliveryText {
  time,
  chooseTime,
  changeTime,
  unavailable,
  fee,
  standard,
  standardHint,
  warehouse,
  warehouseHint,
  fulfilledBy,
}

const _checkoutDeliveryTranslations = <String, Map<CheckoutDeliveryText, String>>{
  'en': {
    CheckoutDeliveryText.time: 'Delivery time',
    CheckoutDeliveryText.chooseTime: 'Choose a delivery time',
    CheckoutDeliveryText.changeTime: 'Change delivery time',
    CheckoutDeliveryText.unavailable: 'No delivery times available',
    CheckoutDeliveryText.fee: 'Delivery {value}',
    CheckoutDeliveryText.standard: 'Standard delivery',
    CheckoutDeliveryText.standardHint:
        'Fulfilled by your selected local stores',
    CheckoutDeliveryText.warehouse: 'Warehouse delivery',
    CheckoutDeliveryText.warehouseHint:
        'Check stocked warehouses and Micro hubs near this address',
    CheckoutDeliveryText.fulfilledBy: 'Fulfilled by {value}',
  },
  'ta': {
    CheckoutDeliveryText.time: 'விநியோக நேரம்',
    CheckoutDeliveryText.chooseTime: 'விநியோக நேரத்தைத் தேர்ந்தெடுக்கவும்',
    CheckoutDeliveryText.changeTime: 'விநியோக நேரத்தை மாற்று',
    CheckoutDeliveryText.unavailable: 'விநியோக நேரங்கள் கிடைக்கவில்லை',
    CheckoutDeliveryText.fee: 'விநியோகக் கட்டணம் {value}',
    CheckoutDeliveryText.standard: 'வழக்கமான விநியோகம்',
    CheckoutDeliveryText.standardHint:
        'நீங்கள் தேர்ந்தெடுத்த உள்ளூர்க் கடைகள் மூலம் விநியோகம்',
    CheckoutDeliveryText.warehouse: 'கிடங்கிலிருந்து விநியோகம்',
    CheckoutDeliveryText.warehouseHint:
        'இந்த முகவரிக்கு அருகிலுள்ள கிடங்குகளிலும் சிறிய விநியோக மையங்களிலும் இருப்பைச் சரிபார்க்கவும்',
    CheckoutDeliveryText.fulfilledBy: '{value} மூலம் விநியோகம்',
  },
  'hi': {
    CheckoutDeliveryText.time: 'डिलीवरी का समय',
    CheckoutDeliveryText.chooseTime: 'डिलीवरी का समय चुनें',
    CheckoutDeliveryText.changeTime: 'डिलीवरी का समय बदलें',
    CheckoutDeliveryText.unavailable: 'डिलीवरी का कोई समय उपलब्ध नहीं है',
    CheckoutDeliveryText.fee: 'डिलीवरी शुल्क {value}',
    CheckoutDeliveryText.standard: 'सामान्य डिलीवरी',
    CheckoutDeliveryText.standardHint:
        'आपकी चुनी हुई स्थानीय दुकानों से डिलीवरी',
    CheckoutDeliveryText.warehouse: 'गोदाम से डिलीवरी',
    CheckoutDeliveryText.warehouseHint:
        'इस पते के पास के गोदामों और छोटे वितरण केंद्रों में स्टॉक देखें',
    CheckoutDeliveryText.fulfilledBy: '{value} से डिलीवरी',
  },
  'te': {
    CheckoutDeliveryText.time: 'డెలివరీ సమయం',
    CheckoutDeliveryText.chooseTime: 'డెలివరీ సమయాన్ని ఎంచుకోండి',
    CheckoutDeliveryText.changeTime: 'డెలివరీ సమయాన్ని మార్చండి',
    CheckoutDeliveryText.unavailable: 'డెలివరీ సమయాలు అందుబాటులో లేవు',
    CheckoutDeliveryText.fee: 'డెలివరీ రుసుము {value}',
    CheckoutDeliveryText.standard: 'సాధారణ డెలివరీ',
    CheckoutDeliveryText.standardHint:
        'మీరు ఎంచుకున్న స్థానిక దుకాణాల నుంచి డెలివరీ',
    CheckoutDeliveryText.warehouse: 'గిడ్డంగి నుంచి డెలివరీ',
    CheckoutDeliveryText.warehouseHint:
        'ఈ చిరునామాకు దగ్గరలోని గిడ్డంగులు, చిన్న పంపిణీ కేంద్రాల్లో స్టాక్‌ను చూడండి',
    CheckoutDeliveryText.fulfilledBy: '{value} నుంచి డెలివరీ',
  },
  'kn': {
    CheckoutDeliveryText.time: 'ವಿತರಣಾ ಸಮಯ',
    CheckoutDeliveryText.chooseTime: 'ವಿತರಣಾ ಸಮಯ ಆಯ್ಕೆಮಾಡಿ',
    CheckoutDeliveryText.changeTime: 'ವಿತರಣಾ ಸಮಯ ಬದಲಾಯಿಸಿ',
    CheckoutDeliveryText.unavailable: 'ವಿತರಣಾ ಸಮಯಗಳು ಲಭ್ಯವಿಲ್ಲ',
    CheckoutDeliveryText.fee: 'ವಿತರಣಾ ಶುಲ್ಕ {value}',
    CheckoutDeliveryText.standard: 'ಸಾಮಾನ್ಯ ವಿತರಣೆ',
    CheckoutDeliveryText.standardHint:
        'ನೀವು ಆಯ್ಕೆಮಾಡಿದ ಸ್ಥಳೀಯ ಅಂಗಡಿಗಳಿಂದ ವಿತರಣೆ',
    CheckoutDeliveryText.warehouse: 'ಗೋದಾಮಿನಿಂದ ವಿತರಣೆ',
    CheckoutDeliveryText.warehouseHint:
        'ಈ ವಿಳಾಸದ ಹತ್ತಿರದ ಗೋದಾಮುಗಳು ಮತ್ತು ಸಣ್ಣ ವಿತರಣಾ ಕೇಂದ್ರಗಳಲ್ಲಿ ದಾಸ್ತಾನು ಪರಿಶೀಲಿಸಿ',
    CheckoutDeliveryText.fulfilledBy: '{value} ಮೂಲಕ ವಿತರಣೆ',
  },
  'ml': {
    CheckoutDeliveryText.time: 'വിതരണ സമയം',
    CheckoutDeliveryText.chooseTime: 'വിതരണ സമയം തിരഞ്ഞെടുക്കുക',
    CheckoutDeliveryText.changeTime: 'വിതരണ സമയം മാറ്റുക',
    CheckoutDeliveryText.unavailable: 'വിതരണ സമയങ്ങൾ ലഭ്യമല്ല',
    CheckoutDeliveryText.fee: 'വിതരണ നിരക്ക് {value}',
    CheckoutDeliveryText.standard: 'സാധാരണ വിതരണം',
    CheckoutDeliveryText.standardHint:
        'നിങ്ങൾ തിരഞ്ഞെടുത്ത പ്രാദേശിക കടകളിൽ നിന്നുള്ള വിതരണം',
    CheckoutDeliveryText.warehouse: 'വെയർഹൗസിൽ നിന്നുള്ള വിതരണം',
    CheckoutDeliveryText.warehouseHint:
        'ഈ വിലാസത്തിന് സമീപമുള്ള വെയർഹൗസുകളിലും ചെറു വിതരണ കേന്ദ്രങ്ങളിലും സ്റ്റോക്ക് പരിശോധിക്കുക',
    CheckoutDeliveryText.fulfilledBy: '{value} വഴിയുള്ള വിതരണം',
  },
  'mr': {
    CheckoutDeliveryText.time: 'वितरणाची वेळ',
    CheckoutDeliveryText.chooseTime: 'वितरणाची वेळ निवडा',
    CheckoutDeliveryText.changeTime: 'वितरणाची वेळ बदला',
    CheckoutDeliveryText.unavailable: 'वितरणाची कोणतीही वेळ उपलब्ध नाही',
    CheckoutDeliveryText.fee: 'वितरण शुल्क {value}',
    CheckoutDeliveryText.standard: 'सामान्य वितरण',
    CheckoutDeliveryText.standardHint:
        'तुम्ही निवडलेल्या स्थानिक दुकानांतून वितरण',
    CheckoutDeliveryText.warehouse: 'गोदामातून वितरण',
    CheckoutDeliveryText.warehouseHint:
        'या पत्त्याजवळील गोदामे आणि लहान वितरण केंद्रांमधील साठा तपासा',
    CheckoutDeliveryText.fulfilledBy: '{value} मार्फत वितरण',
  },
  'bn': {
    CheckoutDeliveryText.time: 'ডেলিভারির সময়',
    CheckoutDeliveryText.chooseTime: 'ডেলিভারির সময় বেছে নিন',
    CheckoutDeliveryText.changeTime: 'ডেলিভারির সময় বদলান',
    CheckoutDeliveryText.unavailable: 'ডেলিভারির কোনো সময় উপলব্ধ নেই',
    CheckoutDeliveryText.fee: 'ডেলিভারি ফি {value}',
    CheckoutDeliveryText.standard: 'সাধারণ ডেলিভারি',
    CheckoutDeliveryText.standardHint:
        'আপনার বাছা স্থানীয় দোকান থেকে ডেলিভারি',
    CheckoutDeliveryText.warehouse: 'গুদাম থেকে ডেলিভারি',
    CheckoutDeliveryText.warehouseHint:
        'এই ঠিকানার কাছের গুদাম ও ছোট বিতরণ কেন্দ্রে স্টক দেখুন',
    CheckoutDeliveryText.fulfilledBy: '{value} থেকে ডেলিভারি',
  },
  'gu': {
    CheckoutDeliveryText.time: 'ડિલિવરીનો સમય',
    CheckoutDeliveryText.chooseTime: 'ડિલિવરીનો સમય પસંદ કરો',
    CheckoutDeliveryText.changeTime: 'ડિલિવરીનો સમય બદલો',
    CheckoutDeliveryText.unavailable: 'ડિલિવરીનો કોઈ સમય ઉપલબ્ધ નથી',
    CheckoutDeliveryText.fee: 'ડિલિવરી શુલ્ક {value}',
    CheckoutDeliveryText.standard: 'સામાન્ય ડિલિવરી',
    CheckoutDeliveryText.standardHint:
        'તમે પસંદ કરેલી સ્થાનિક દુકાનોમાંથી ડિલિવરી',
    CheckoutDeliveryText.warehouse: 'ગોદામમાંથી ડિલિવરી',
    CheckoutDeliveryText.warehouseHint:
        'આ સરનામા નજીકનાં ગોદામો અને નાનાં વિતરણ કેન્દ્રોમાં સ્ટોક તપાસો',
    CheckoutDeliveryText.fulfilledBy: '{value} મારફતે ડિલિવરી',
  },
};

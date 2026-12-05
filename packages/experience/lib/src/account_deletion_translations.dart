part of 'localization.dart';

enum AccountDeletionText {
  title,
  entry,
  deleteAccount,
  warning,
  schedule,
  prompt,
  instructions,
  confirmation,
  reason,
  status,
  check,
  noSchedule,
  scheduledUntil,
  cancelled,
  completed,
  unavailable,
  refresh,
  keep,
  keepTitle,
  goBack,
  cancelledStatus,
  keepBody,
  scheduled,
  scheduleUnconfirmed,
  cancellationUnconfirmed,
}

const _accountDeletionTranslations = <String, Map<AccountDeletionText, String>>{
  'en': {
    AccountDeletionText.title: 'Account privacy',
    AccountDeletionText.entry: 'Export your data or schedule account deletion',
    AccountDeletionText.deleteAccount: 'Delete account',
    AccountDeletionText.warning:
        'You have 30 days to recover your account after scheduling deletion. This affects every Planext4u role on this account.',
    AccountDeletionText.schedule: 'Schedule deletion',
    AccountDeletionText.prompt: 'Schedule account deletion?',
    AccountDeletionText.instructions:
        'To confirm, type the following phrase exactly.',
    AccountDeletionText.confirmation: 'Confirmation',
    AccountDeletionText.reason: 'Reason (optional)',
    AccountDeletionText.status: 'Deletion status',
    AccountDeletionText.check:
        'Check your current request and original effective time.',
    AccountDeletionText.noSchedule: 'No account deletion is scheduled.',
    AccountDeletionText.scheduledUntil:
        'Scheduled for {time}. You can cancel before this time.',
    AccountDeletionText.cancelled: 'Account deletion cancelled.',
    AccountDeletionText.completed: 'The account deletion request is complete.',
    AccountDeletionText.unavailable:
        'The current deletion status could not be verified. Refresh to check again.',
    AccountDeletionText.refresh: 'Refresh status',
    AccountDeletionText.keep: 'Keep account',
    AccountDeletionText.keepTitle: 'Keep your account?',
    AccountDeletionText.goBack: 'Go back',
    AccountDeletionText.cancelledStatus:
        'Your previous request was cancelled. You can keep using your account.',
    AccountDeletionText.keepBody:
        'Cancel the scheduled deletion and keep using this account.',
    AccountDeletionText.scheduled: 'Deletion scheduled for {time}.',
    AccountDeletionText.scheduleUnconfirmed:
        'Scheduling could not be confirmed. Refresh the status before trying again.',
    AccountDeletionText.cancellationUnconfirmed:
        'Cancellation could not be confirmed. Refresh the status before trying again.',
  },
  'ta': {
    AccountDeletionText.title: 'கணக்குத் தனியுரிமை',
    AccountDeletionText.entry:
        'உங்கள் தரவை ஏற்றுமதி செய்யவும் அல்லது கணக்கை நீக்கத் திட்டமிடவும்',
    AccountDeletionText.deleteAccount: 'கணக்கை நீக்கு',
    AccountDeletionText.warning:
        'கணக்கை நீக்கத் திட்டமிட்ட பின் அதை மீட்டெடுக்க 30 நாட்கள் உண்டு. இது இந்தக் கணக்கின் எல்லா Planext4u பங்குகளுக்கும் பொருந்தும்.',
    AccountDeletionText.schedule: 'நீக்கத்தைத் திட்டமிடு',
    AccountDeletionText.prompt: 'கணக்கை நீக்கத் திட்டமிடவா?',
    AccountDeletionText.instructions:
        'உறுதிப்படுத்த, கீழுள்ள சொற்றொடரை அப்படியே தட்டச்சு செய்யவும்.',
    AccountDeletionText.confirmation: 'உறுதிப்படுத்தல்',
    AccountDeletionText.reason: 'காரணம் (விருப்பம்)',
    AccountDeletionText.status: 'நீக்க நிலை',
    AccountDeletionText.check:
        'தற்போதைய கோரிக்கையையும் அது நடைமுறைக்கு வரும் நேரத்தையும் சரிபார்க்கவும்.',
    AccountDeletionText.noSchedule: 'கணக்கை நீக்கத் திட்டமிடப்படவில்லை.',
    AccountDeletionText.scheduledUntil:
        '{time} மணிக்கு நீக்கத் திட்டமிடப்பட்டுள்ளது. அதற்கு முன் ரத்து செய்யலாம்.',
    AccountDeletionText.cancelled: 'கணக்கு நீக்கம் ரத்து செய்யப்பட்டது.',
    AccountDeletionText.completed: 'கணக்கு நீக்கக் கோரிக்கை முடிந்தது.',
    AccountDeletionText.unavailable:
        'தற்போதைய நீக்க நிலையை உறுதிப்படுத்த முடியவில்லை. மீண்டும் புதுப்பித்துச் சரிபார்க்கவும்.',
    AccountDeletionText.refresh: 'நிலையைப் புதுப்பி',
    AccountDeletionText.keep: 'கணக்கை வைத்திரு',
    AccountDeletionText.keepTitle: 'உங்கள் கணக்கை வைத்திருக்கவா?',
    AccountDeletionText.goBack: 'திரும்பிச் செல்',
    AccountDeletionText.cancelledStatus:
        'முந்தைய கோரிக்கை ரத்து செய்யப்பட்டது. உங்கள் கணக்கைத் தொடர்ந்து பயன்படுத்தலாம்.',
    AccountDeletionText.keepBody:
        'திட்டமிட்ட நீக்கத்தை ரத்து செய்து இந்தக் கணக்கைத் தொடர்ந்து பயன்படுத்தவும்.',
    AccountDeletionText.scheduled:
        '{time} மணிக்கு நீக்கத் திட்டமிடப்பட்டுள்ளது.',
    AccountDeletionText.scheduleUnconfirmed:
        'நீக்கத்தைத் திட்டமிட்டதை உறுதிப்படுத்த முடியவில்லை. மீண்டும் முயலும் முன் நிலையைப் புதுப்பிக்கவும்.',
    AccountDeletionText.cancellationUnconfirmed:
        'ரத்து செய்ததை உறுதிப்படுத்த முடியவில்லை. மீண்டும் முயலும் முன் நிலையைப் புதுப்பிக்கவும்.',
  },
  'hi': {
    AccountDeletionText.title: 'खाते की गोपनीयता',
    AccountDeletionText.entry:
        'अपना डेटा निर्यात करें या खाता हटाने का समय तय करें',
    AccountDeletionText.deleteAccount: 'खाता हटाएँ',
    AccountDeletionText.warning:
        'खाता हटाने का समय तय करने के बाद उसे वापस पाने के लिए 30 दिन मिलते हैं। यह इस खाते की सभी Planext4u भूमिकाओं पर लागू होता है।',
    AccountDeletionText.schedule: 'हटाने का समय तय करें',
    AccountDeletionText.prompt: 'खाता हटाने का समय तय करें?',
    AccountDeletionText.instructions:
        'पुष्टि के लिए नीचे दिया गया वाक्य ठीक वैसा ही लिखें।',
    AccountDeletionText.confirmation: 'पुष्टि',
    AccountDeletionText.reason: 'कारण (वैकल्पिक)',
    AccountDeletionText.status: 'खाता हटाने की स्थिति',
    AccountDeletionText.check:
        'अपना मौजूदा अनुरोध और उसके प्रभावी होने का समय देखें।',
    AccountDeletionText.noSchedule: 'खाता हटाने का कोई अनुरोध तय नहीं है।',
    AccountDeletionText.scheduledUntil:
        '{time} के लिए तय है। आप इस समय से पहले रद्द कर सकते हैं।',
    AccountDeletionText.cancelled: 'खाता हटाने का अनुरोध रद्द हो गया।',
    AccountDeletionText.completed: 'खाता हटाने का अनुरोध पूरा हो गया।',
    AccountDeletionText.unavailable:
        'खाता हटाने की मौजूदा स्थिति की पुष्टि नहीं हुई। फिर से जाँचने के लिए रीफ़्रेश करें।',
    AccountDeletionText.refresh: 'स्थिति रीफ़्रेश करें',
    AccountDeletionText.keep: 'खाता बनाए रखें',
    AccountDeletionText.keepTitle: 'अपना खाता बनाए रखें?',
    AccountDeletionText.goBack: 'वापस जाएँ',
    AccountDeletionText.cancelledStatus:
        'आपका पिछला अनुरोध रद्द हो गया। आप अपना खाता इस्तेमाल कर सकते हैं।',
    AccountDeletionText.keepBody:
        'तय किया गया हटाना रद्द करें और इस खाते का इस्तेमाल जारी रखें।',
    AccountDeletionText.scheduled: 'खाता हटाना {time} के लिए तय है।',
    AccountDeletionText.scheduleUnconfirmed:
        'खाता हटाने का समय तय होने की पुष्टि नहीं हुई। दोबारा कोशिश से पहले स्थिति रीफ़्रेश करें।',
    AccountDeletionText.cancellationUnconfirmed:
        'रद्द होने की पुष्टि नहीं हुई। दोबारा कोशिश से पहले स्थिति रीफ़्रेश करें।',
  },
  'te': {
    AccountDeletionText.title: 'ఖాతా గోప్యత',
    AccountDeletionText.entry:
        'మీ డేటాను ఎగుమతి చేయండి లేదా ఖాతా తొలగింపును షెడ్యూల్ చేయండి',
    AccountDeletionText.deleteAccount: 'ఖాతాను తొలగించండి',
    AccountDeletionText.warning:
        'తొలగింపును షెడ్యూల్ చేసిన తర్వాత ఖాతాను తిరిగి పొందడానికి 30 రోజులు ఉంటాయి. ఇది ఈ ఖాతాలోని అన్ని Planext4u పాత్రలకు వర్తిస్తుంది.',
    AccountDeletionText.schedule: 'తొలగింపును షెడ్యూల్ చేయండి',
    AccountDeletionText.prompt: 'ఖాతా తొలగింపును షెడ్యూల్ చేయాలా?',
    AccountDeletionText.instructions:
        'నిర్ధారించడానికి కింది పదబంధాన్ని యథాతథంగా టైప్ చేయండి.',
    AccountDeletionText.confirmation: 'నిర్ధారణ',
    AccountDeletionText.reason: 'కారణం (ఐచ్ఛికం)',
    AccountDeletionText.status: 'తొలగింపు స్థితి',
    AccountDeletionText.check:
        'మీ ప్రస్తుత అభ్యర్థనను, అది అమలయ్యే సమయాన్ని తనిఖీ చేయండి.',
    AccountDeletionText.noSchedule: 'ఖాతా తొలగింపు షెడ్యూల్ కాలేదు.',
    AccountDeletionText.scheduledUntil:
        '{time}కి షెడ్యూల్ చేయబడింది. ఈ సమయానికి ముందు రద్దు చేయవచ్చు.',
    AccountDeletionText.cancelled: 'ఖాతా తొలగింపు రద్దయింది.',
    AccountDeletionText.completed: 'ఖాతా తొలగింపు అభ్యర్థన పూర్తయింది.',
    AccountDeletionText.unavailable:
        'ప్రస్తుత తొలగింపు స్థితిని నిర్ధారించలేకపోయాము. మళ్లీ తనిఖీ చేయడానికి రిఫ్రెష్ చేయండి.',
    AccountDeletionText.refresh: 'స్థితిని రిఫ్రెష్ చేయండి',
    AccountDeletionText.keep: 'ఖాతాను ఉంచండి',
    AccountDeletionText.keepTitle: 'మీ ఖాతాను ఉంచాలా?',
    AccountDeletionText.goBack: 'వెనక్కి వెళ్లండి',
    AccountDeletionText.cancelledStatus:
        'మీ మునుపటి అభ్యర్థన రద్దయింది. మీరు మీ ఖాతాను ఉపయోగించడం కొనసాగించవచ్చు.',
    AccountDeletionText.keepBody:
        'షెడ్యూల్ చేసిన తొలగింపును రద్దు చేసి ఈ ఖాతాను ఉపయోగించడం కొనసాగించండి.',
    AccountDeletionText.scheduled: 'తొలగింపు {time}కి షెడ్యూల్ చేయబడింది.',
    AccountDeletionText.scheduleUnconfirmed:
        'తొలగింపు షెడ్యూల్ అయిందని నిర్ధారించలేకపోయాము. మళ్లీ ప్రయత్నించే ముందు స్థితిని రిఫ్రెష్ చేయండి.',
    AccountDeletionText.cancellationUnconfirmed:
        'రద్దయిందని నిర్ధారించలేకపోయాము. మళ్లీ ప్రయత్నించే ముందు స్థితిని రిఫ్రెష్ చేయండి.',
  },
  'kn': {
    AccountDeletionText.title: 'ಖಾತೆಯ ಗೌಪ್ಯತೆ',
    AccountDeletionText.entry:
        'ನಿಮ್ಮ ಡೇಟಾವನ್ನು ರಫ್ತು ಮಾಡಿ ಅಥವಾ ಖಾತೆ ಅಳಿಸುವಿಕೆಯನ್ನು ನಿಗದಿಪಡಿಸಿ',
    AccountDeletionText.deleteAccount: 'ಖಾತೆಯನ್ನು ಅಳಿಸಿ',
    AccountDeletionText.warning:
        'ಅಳಿಸುವಿಕೆಯನ್ನು ನಿಗದಿಪಡಿಸಿದ ನಂತರ ಖಾತೆಯನ್ನು ಮರಳಿ ಪಡೆಯಲು 30 ದಿನಗಳಿವೆ. ಇದು ಈ ಖಾತೆಯ ಎಲ್ಲ Planext4u ಪಾತ್ರಗಳಿಗೆ ಅನ್ವಯಿಸುತ್ತದೆ.',
    AccountDeletionText.schedule: 'ಅಳಿಸುವಿಕೆಯನ್ನು ನಿಗದಿಪಡಿಸಿ',
    AccountDeletionText.prompt: 'ಖಾತೆ ಅಳಿಸುವಿಕೆಯನ್ನು ನಿಗದಿಪಡಿಸಬೇಕೇ?',
    AccountDeletionText.instructions:
        'ದೃಢೀಕರಿಸಲು ಕೆಳಗಿನ ಪದಗುಚ್ಛವನ್ನು ಹಾಗೆಯೇ ಟೈಪ್ ಮಾಡಿ.',
    AccountDeletionText.confirmation: 'ದೃಢೀಕರಣ',
    AccountDeletionText.reason: 'ಕಾರಣ (ಐಚ್ಛಿಕ)',
    AccountDeletionText.status: 'ಅಳಿಸುವಿಕೆಯ ಸ್ಥಿತಿ',
    AccountDeletionText.check:
        'ನಿಮ್ಮ ಪ್ರಸ್ತುತ ವಿನಂತಿ ಮತ್ತು ಅದು ಜಾರಿಯಾಗುವ ಸಮಯವನ್ನು ಪರಿಶೀಲಿಸಿ.',
    AccountDeletionText.noSchedule: 'ಖಾತೆ ಅಳಿಸುವಿಕೆಯನ್ನು ನಿಗದಿಪಡಿಸಿಲ್ಲ.',
    AccountDeletionText.scheduledUntil:
        '{time}ಕ್ಕೆ ನಿಗದಿಯಾಗಿದೆ. ಈ ಸಮಯಕ್ಕೂ ಮೊದಲು ರದ್ದುಗೊಳಿಸಬಹುದು.',
    AccountDeletionText.cancelled: 'ಖಾತೆ ಅಳಿಸುವಿಕೆಯನ್ನು ರದ್ದುಗೊಳಿಸಲಾಗಿದೆ.',
    AccountDeletionText.completed: 'ಖಾತೆ ಅಳಿಸುವಿಕೆ ವಿನಂತಿ ಪೂರ್ಣಗೊಂಡಿದೆ.',
    AccountDeletionText.unavailable:
        'ಪ್ರಸ್ತುತ ಅಳಿಸುವಿಕೆ ಸ್ಥಿತಿಯನ್ನು ದೃಢೀಕರಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೊಮ್ಮೆ ಪರಿಶೀಲಿಸಲು ರಿಫ್ರೆಶ್ ಮಾಡಿ.',
    AccountDeletionText.refresh: 'ಸ್ಥಿತಿಯನ್ನು ರಿಫ್ರೆಶ್ ಮಾಡಿ',
    AccountDeletionText.keep: 'ಖಾತೆಯನ್ನು ಉಳಿಸಿಕೊಳ್ಳಿ',
    AccountDeletionText.keepTitle: 'ನಿಮ್ಮ ಖಾತೆಯನ್ನು ಉಳಿಸಿಕೊಳ್ಳಬೇಕೇ?',
    AccountDeletionText.goBack: 'ಹಿಂದಕ್ಕೆ ಹೋಗಿ',
    AccountDeletionText.cancelledStatus:
        'ನಿಮ್ಮ ಹಿಂದಿನ ವಿನಂತಿಯನ್ನು ರದ್ದುಗೊಳಿಸಲಾಗಿದೆ. ನಿಮ್ಮ ಖಾತೆಯನ್ನು ಬಳಸುವುದನ್ನು ಮುಂದುವರಿಸಬಹುದು.',
    AccountDeletionText.keepBody:
        'ನಿಗದಿತ ಅಳಿಸುವಿಕೆಯನ್ನು ರದ್ದುಗೊಳಿಸಿ ಮತ್ತು ಈ ಖಾತೆಯನ್ನು ಬಳಸುವುದನ್ನು ಮುಂದುವರಿಸಿ.',
    AccountDeletionText.scheduled: 'ಅಳಿಸುವಿಕೆಯನ್ನು {time}ಕ್ಕೆ ನಿಗದಿಪಡಿಸಲಾಗಿದೆ.',
    AccountDeletionText.scheduleUnconfirmed:
        'ಅಳಿಸುವಿಕೆ ನಿಗದಿಯಾಗಿದೆಯೆಂದು ದೃಢೀಕರಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸುವ ಮೊದಲು ಸ್ಥಿತಿಯನ್ನು ರಿಫ್ರೆಶ್ ಮಾಡಿ.',
    AccountDeletionText.cancellationUnconfirmed:
        'ರದ್ದುಗೊಂಡಿರುವುದನ್ನು ದೃಢೀಕರಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸುವ ಮೊದಲು ಸ್ಥಿತಿಯನ್ನು ರಿಫ್ರೆಶ್ ಮಾಡಿ.',
  },
  'ml': {
    AccountDeletionText.title: 'അക്കൗണ്ട് സ്വകാര്യത',
    AccountDeletionText.entry:
        'നിങ്ങളുടെ ഡാറ്റ കയറ്റുമതി ചെയ്യുക അല്ലെങ്കിൽ അക്കൗണ്ട് ഇല്ലാതാക്കൽ ഷെഡ്യൂൾ ചെയ്യുക',
    AccountDeletionText.deleteAccount: 'അക്കൗണ്ട് ഇല്ലാതാക്കുക',
    AccountDeletionText.warning:
        'ഇല്ലാതാക്കൽ ഷെഡ്യൂൾ ചെയ്‌ത ശേഷം അക്കൗണ്ട് വീണ്ടെടുക്കാൻ 30 ദിവസം ലഭിക്കും. ഇത് ഈ അക്കൗണ്ടിലെ എല്ലാ Planext4u റോളുകൾക്കും ബാധകമാണ്.',
    AccountDeletionText.schedule: 'ഇല്ലാതാക്കൽ ഷെഡ്യൂൾ ചെയ്യുക',
    AccountDeletionText.prompt: 'അക്കൗണ്ട് ഇല്ലാതാക്കൽ ഷെഡ്യൂൾ ചെയ്യണോ?',
    AccountDeletionText.instructions:
        'സ്ഥിരീകരിക്കാൻ താഴെയുള്ള വാചകം അതേപടി ടൈപ്പ് ചെയ്യുക.',
    AccountDeletionText.confirmation: 'സ്ഥിരീകരണം',
    AccountDeletionText.reason: 'കാരണം (ഐച്ഛികം)',
    AccountDeletionText.status: 'ഇല്ലാതാക്കലിന്റെ നില',
    AccountDeletionText.check:
        'നിലവിലെ അഭ്യർത്ഥനയും അത് പ്രാബല്യത്തിൽ വരുന്ന സമയവും പരിശോധിക്കുക.',
    AccountDeletionText.noSchedule:
        'അക്കൗണ്ട് ഇല്ലാതാക്കൽ ഷെഡ്യൂൾ ചെയ്തിട്ടില്ല.',
    AccountDeletionText.scheduledUntil:
        '{time}-ന് ഷെഡ്യൂൾ ചെയ്‌തു. അതിനു മുമ്പ് റദ്ദാക്കാം.',
    AccountDeletionText.cancelled: 'അക്കൗണ്ട് ഇല്ലാതാക്കൽ റദ്ദാക്കി.',
    AccountDeletionText.completed:
        'അക്കൗണ്ട് ഇല്ലാതാക്കാനുള്ള അഭ്യർത്ഥന പൂർത്തിയായി.',
    AccountDeletionText.unavailable:
        'നിലവിലെ ഇല്ലാതാക്കൽ നില സ്ഥിരീകരിക്കാനായില്ല. വീണ്ടും പരിശോധിക്കാൻ പുതുക്കുക.',
    AccountDeletionText.refresh: 'നില പുതുക്കുക',
    AccountDeletionText.keep: 'അക്കൗണ്ട് നിലനിർത്തുക',
    AccountDeletionText.keepTitle: 'നിങ്ങളുടെ അക്കൗണ്ട് നിലനിർത്തണോ?',
    AccountDeletionText.goBack: 'തിരികെ പോകുക',
    AccountDeletionText.cancelledStatus:
        'നിങ്ങളുടെ മുൻ അഭ്യർത്ഥന റദ്ദാക്കി. അക്കൗണ്ട് ഉപയോഗിക്കുന്നത് തുടരാം.',
    AccountDeletionText.keepBody:
        'ഷെഡ്യൂൾ ചെയ്ത ഇല്ലാതാക്കൽ റദ്ദാക്കി ഈ അക്കൗണ്ട് ഉപയോഗിക്കുന്നത് തുടരുക.',
    AccountDeletionText.scheduled: 'ഇല്ലാതാക്കൽ {time}-ന് ഷെഡ്യൂൾ ചെയ്‌തു.',
    AccountDeletionText.scheduleUnconfirmed:
        'ഷെഡ്യൂൾ ചെയ്‌തത് സ്ഥിരീകരിക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുന്നതിന് മുമ്പ് നില പുതുക്കുക.',
    AccountDeletionText.cancellationUnconfirmed:
        'റദ്ദാക്കൽ സ്ഥിരീകരിക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുന്നതിന് മുമ്പ് നില പുതുക്കുക.',
  },
  'mr': {
    AccountDeletionText.title: 'खात्याची गोपनीयता',
    AccountDeletionText.entry:
        'तुमचा डेटा निर्यात करा किंवा खाते हटवण्याची विनंती करा',
    AccountDeletionText.deleteAccount: 'खाते हटवा',
    AccountDeletionText.warning:
        'खाते हटवण्याची विनंती केल्यानंतर ते परत मिळवण्यासाठी 30 दिवस मिळतात. हे या खात्याच्या सर्व Planext4u भूमिकांना लागू होते.',
    AccountDeletionText.schedule: 'हटवण्याची विनंती करा',
    AccountDeletionText.prompt: 'खाते हटवण्याची विनंती करायची?',
    AccountDeletionText.instructions:
        'पुष्टी करण्यासाठी खालील वाक्य जसेच्या तसे टाइप करा.',
    AccountDeletionText.confirmation: 'पुष्टी',
    AccountDeletionText.reason: 'कारण (ऐच्छिक)',
    AccountDeletionText.status: 'खाते हटवण्याची स्थिती',
    AccountDeletionText.check: 'सध्याची विनंती आणि ती लागू होण्याची वेळ तपासा.',
    AccountDeletionText.noSchedule: 'खाते हटवण्याची विनंती नियोजित नाही.',
    AccountDeletionText.scheduledUntil:
        '{time} वाजता नियोजित आहे. त्याआधी रद्द करू शकता.',
    AccountDeletionText.cancelled: 'खाते हटवण्याची विनंती रद्द केली.',
    AccountDeletionText.completed: 'खाते हटवण्याची विनंती पूर्ण झाली.',
    AccountDeletionText.unavailable:
        'खाते हटवण्याची सध्याची स्थिती पडताळता आली नाही. पुन्हा तपासण्यासाठी रिफ्रेश करा.',
    AccountDeletionText.refresh: 'स्थिती रिफ्रेश करा',
    AccountDeletionText.keep: 'खाते ठेवा',
    AccountDeletionText.keepTitle: 'तुमचे खाते ठेवायचे?',
    AccountDeletionText.goBack: 'मागे जा',
    AccountDeletionText.cancelledStatus:
        'तुमची आधीची विनंती रद्द झाली. तुम्ही तुमचे खाते वापरत राहू शकता.',
    AccountDeletionText.keepBody:
        'नियोजित विनंती रद्द करा आणि हे खाते वापरत राहा.',
    AccountDeletionText.scheduled: 'खाते हटवणे {time} वाजता नियोजित आहे.',
    AccountDeletionText.scheduleUnconfirmed:
        'विनंती नियोजित झाल्याची पुष्टी करता आली नाही. पुन्हा प्रयत्न करण्यापूर्वी स्थिती रिफ्रेश करा.',
    AccountDeletionText.cancellationUnconfirmed:
        'विनंती रद्द झाल्याची पुष्टी करता आली नाही. पुन्हा प्रयत्न करण्यापूर्वी स्थिती रिफ्रेश करा.',
  },
  'bn': {
    AccountDeletionText.title: 'অ্যাকাউন্টের গোপনীয়তা',
    AccountDeletionText.entry:
        'আপনার ডেটা রপ্তানি করুন অথবা অ্যাকাউন্ট মুছে ফেলার সময় নির্ধারণ করুন',
    AccountDeletionText.deleteAccount: 'অ্যাকাউন্ট মুছুন',
    AccountDeletionText.warning:
        'মুছে ফেলার সময় নির্ধারণের পর অ্যাকাউন্ট ফেরত পাওয়ার জন্য ৩০ দিন পাবেন। এটি এই অ্যাকাউন্টের সব Planext4u ভূমিকায় প্রযোজ্য।',
    AccountDeletionText.schedule: 'মুছে ফেলার সময় নির্ধারণ করুন',
    AccountDeletionText.prompt: 'অ্যাকাউন্ট মুছে ফেলার সময় নির্ধারণ করবেন?',
    AccountDeletionText.instructions:
        'নিশ্চিত করতে নিচের বাক্যাংশটি হুবহু লিখুন।',
    AccountDeletionText.confirmation: 'নিশ্চিতকরণ',
    AccountDeletionText.reason: 'কারণ (ঐচ্ছিক)',
    AccountDeletionText.status: 'মুছে ফেলার অবস্থা',
    AccountDeletionText.check:
        'বর্তমান অনুরোধ ও সেটি কার্যকর হওয়ার সময় দেখুন।',
    AccountDeletionText.noSchedule: 'অ্যাকাউন্ট মুছে ফেলার সময় নির্ধারিত নেই।',
    AccountDeletionText.scheduledUntil:
        '{time}-এ মুছে ফেলা হবে। এর আগে বাতিল করতে পারবেন।',
    AccountDeletionText.cancelled: 'অ্যাকাউন্ট মুছে ফেলার অনুরোধ বাতিল হয়েছে।',
    AccountDeletionText.completed:
        'অ্যাকাউন্ট মুছে ফেলার অনুরোধ সম্পন্ন হয়েছে।',
    AccountDeletionText.unavailable:
        'মুছে ফেলার বর্তমান অবস্থা যাচাই করা যায়নি। আবার দেখতে রিফ্রেশ করুন।',
    AccountDeletionText.refresh: 'অবস্থা রিফ্রেশ করুন',
    AccountDeletionText.keep: 'অ্যাকাউন্ট রাখুন',
    AccountDeletionText.keepTitle: 'আপনার অ্যাকাউন্ট রাখবেন?',
    AccountDeletionText.goBack: 'ফিরে যান',
    AccountDeletionText.cancelledStatus:
        'আগের অনুরোধটি বাতিল হয়েছে। আপনি অ্যাকাউন্ট ব্যবহার চালিয়ে যেতে পারেন।',
    AccountDeletionText.keepBody:
        'নির্ধারিত মুছে ফেলা বাতিল করে এই অ্যাকাউন্ট ব্যবহার চালিয়ে যান।',
    AccountDeletionText.scheduled: '{time}-এ মুছে ফেলার সময় নির্ধারিত হয়েছে।',
    AccountDeletionText.scheduleUnconfirmed:
        'মুছে ফেলার সময় নির্ধারণ নিশ্চিত করা যায়নি। আবার চেষ্টার আগে অবস্থা রিফ্রেশ করুন।',
    AccountDeletionText.cancellationUnconfirmed:
        'বাতিল হওয়া নিশ্চিত করা যায়নি। আবার চেষ্টার আগে অবস্থা রিফ্রেশ করুন।',
  },
  'gu': {
    AccountDeletionText.title: 'ખાતાની ગોપનીયતા',
    AccountDeletionText.entry:
        'તમારો ડેટા નિકાસ કરો અથવા ખાતું કાઢી નાખવાનું નક્કી કરો',
    AccountDeletionText.deleteAccount: 'ખાતું કાઢી નાખો',
    AccountDeletionText.warning:
        'ખાતું કાઢી નાખવાનું નક્કી કર્યા પછી તેને પુનઃપ્રાપ્ત કરવા માટે 30 દિવસ મળશે. આ ખાતાની બધી Planext4u ભૂમિકાઓને લાગુ પડે છે.',
    AccountDeletionText.schedule: 'કાઢી નાખવાનું નક્કી કરો',
    AccountDeletionText.prompt: 'ખાતું કાઢી નાખવાનું નક્કી કરવું છે?',
    AccountDeletionText.instructions:
        'પુષ્ટિ કરવા માટે નીચેનો શબ્દસમૂહ બરાબર એ જ રીતે લખો.',
    AccountDeletionText.confirmation: 'પુષ્ટિ',
    AccountDeletionText.reason: 'કારણ (વૈકલ્પિક)',
    AccountDeletionText.status: 'ખાતું કાઢી નાખવાની સ્થિતિ',
    AccountDeletionText.check:
        'તમારી હાલની વિનંતી અને તે અમલમાં આવવાનો સમય તપાસો.',
    AccountDeletionText.noSchedule: 'ખાતું કાઢી નાખવાનું નક્કી કરેલું નથી.',
    AccountDeletionText.scheduledUntil:
        '{time} માટે નક્કી કરેલું છે. આ સમય પહેલાં તમે રદ કરી શકો છો.',
    AccountDeletionText.cancelled: 'ખાતું કાઢી નાખવાની વિનંતી રદ થઈ.',
    AccountDeletionText.completed: 'ખાતું કાઢી નાખવાની વિનંતી પૂર્ણ થઈ.',
    AccountDeletionText.unavailable:
        'ખાતું કાઢી નાખવાની હાલની સ્થિતિ ચકાસી શકાઈ નથી. ફરી તપાસવા રિફ્રેશ કરો.',
    AccountDeletionText.refresh: 'સ્થિતિ રિફ્રેશ કરો',
    AccountDeletionText.keep: 'ખાતું રાખો',
    AccountDeletionText.keepTitle: 'તમારું ખાતું રાખવું છે?',
    AccountDeletionText.goBack: 'પાછા જાઓ',
    AccountDeletionText.cancelledStatus:
        'તમારી અગાઉની વિનંતી રદ થઈ. તમે તમારું ખાતું વાપરવાનું ચાલુ રાખી શકો છો.',
    AccountDeletionText.keepBody:
        'નક્કી કરેલું કાઢી નાખવાનું રદ કરો અને આ ખાતું વાપરવાનું ચાલુ રાખો.',
    AccountDeletionText.scheduled:
        'ખાતું કાઢી નાખવાનું {time} માટે નક્કી કરેલું છે.',
    AccountDeletionText.scheduleUnconfirmed:
        'ખાતું કાઢી નાખવાનું નક્કી થયું તેની પુષ્ટિ થઈ શકી નથી. ફરી પ્રયાસ કરતાં પહેલાં સ્થિતિ રિફ્રેશ કરો.',
    AccountDeletionText.cancellationUnconfirmed:
        'રદ થયાની પુષ્ટિ થઈ શકી નથી. ફરી પ્રયાસ કરતાં પહેલાં સ્થિતિ રિફ્રેશ કરો.',
  },
};

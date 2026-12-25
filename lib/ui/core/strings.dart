import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import 'site_strings.dart';

/// The words only the app needs, beside the site's.
const _appStrings = <String, (String, String)>{
  // Navigation
  'downloads': ('Downloads', 'التنزيلات'),
  'back': ('Back', 'رجوع'),
  'done': ('Done', 'تم'),
  'choose': ('Choose', 'اختر'),
  'offlineNow': ('No connection. Downloaded surahs still play.', 'لا يوجد اتصال. السور المنزّلة ما زالت تعمل.'),
  'firstOpen': (
    'Connect to the internet once, so the app can fetch the surahs and reciters. After that they stay on your device.',
    'اتصل بالإنترنت مرة واحدة ليجلب التطبيق السور والقرّاء، وستبقى بعدها على جهازك.',
  ),

  // Downloads
  'downloadSurah': ('Download {name}', 'تنزيل {name}'),
  'downloadAll': ('Download all', 'تنزيل الكل'),
  'downloadAllAsk': ('Download {n} surahs?', 'تنزيل {n} سورة؟'),
  'downloadAllBody': ('From {name}. They take about {size} on your device.', 'بصوت {name}. ستشغل نحو {size} من جهازك.'),
  'downloadAllBodyPlain': ('From {name}. A whole Qur’an can take 1 GB or more.', 'بصوت {name}. قد يشغل المصحف كاملًا ١ غيغابايت أو أكثر.'),
  'downloadsIntro': ('These play with no internet.', 'تعمل هذه التلاوات دون إنترنت.'),
  'downloadsEmpty': (
    'Nothing downloaded yet. Tap the download arrow beside a surah to keep it on this device and play it with no internet.',
    'لا توجد تنزيلات بعد. اضغط على سهم التنزيل بجانب السورة لحفظها على جهازك وتشغيلها دون إنترنت.',
  ),
  'downloadsSize': ('Surahs: {n}, {size}', 'السور: {n}، {size}'),
  'underWay': ('On the way', 'قيد التنزيل'),
  'onDevice': ('On this device', 'على هذا الجهاز'),
  'waiting': ('Waiting', 'في الانتظار'),
  'waitingWifi': ('Waiting for Wi-Fi', 'في انتظار الواي فاي'),
  'waitingNetwork': ('Waiting for a connection', 'في انتظار الاتصال'),
  'percentOf': ('{p}% of {size}', '{p}٪ من {size}'),
  'percent': ('{p}%', '{p}٪'),
  'pausedAt': ('Paused at {p}%', 'متوقف عند {p}٪'),
  'pausedShort': ('Paused', 'متوقف'),
  'pauseDownload': ('Pause the download of {name}', 'أوقف تنزيل {name} مؤقتًا'),
  'resumeDownload': ('Continue the download of {name}', 'تابع تنزيل {name}'),
  'pauseAll': ('Pause all', 'إيقاف الكل مؤقتًا'),
  'resumeAll': ('Continue all', 'متابعة الكل'),
  'problem_connection': ('The connection was lost. Try again.', 'انقطع الاتصال. أعد المحاولة.'),
  'problem_storage': ('There isn’t enough space on this device.', 'لا توجد مساحة كافية على هذا الجهاز.'),
  'problem_notFound': ('The recording isn’t available from its server right now.', 'التلاوة غير متاحة من خادمها الآن.'),
  'problem_other': ('The download didn’t finish. Try again.', 'لم يكتمل التنزيل. أعد المحاولة.'),
  'problem_missing': ('The file is no longer on this device. Download it again.', 'لم يعد الملف على هذا الجهاز. نزّله من جديد.'),
  'downloadedMark': ('{name} is on this device', '{name} على هذا الجهاز'),
  'removeDownload': ('Remove from this device', 'إزالة من هذا الجهاز'),
  'removeDownloadAsk': ('Remove {name}?', 'إزالة {name}؟'),
  'removeAllAsk': ('Remove all downloads?', 'إزالة كل التنزيلات؟'),
  'removeReciterAsk': ('Remove these {n} surahs?', 'إزالة هذه السور ({n})؟'),
  'removeBody': ('It frees {size}. You can download again whenever you like.', 'سيوفر ذلك {size}، ويمكنك التنزيل من جديد متى شئت.'),
  'removeAll': ('Remove all', 'إزالة الكل'),
  'remove': ('Remove', 'إزالة'),
  'useMobileData': ('Use mobile data', 'استخدم بيانات الهاتف'),
  'heldForWifi': ('Downloads are waiting for Wi-Fi.', 'التنزيلات في انتظار الواي فاي.'),
  'notifyRunning': ('Downloading recitations', 'جارٍ تنزيل التلاوات'),
  'notifyProgress': ('{a} of {b}', '{a} من {b}'),
  'notifyDone': ('Ready to play offline', 'جاهزة للاستماع دون إنترنت'),
  'notifyDoneBody': ('Downloaded: {n}', 'تم تنزيل: {n}'),
  'notifyFailed': ('Some downloads didn’t finish', 'لم تكتمل بعض التنزيلات'),
  'notifyFailedBody': ('Open Qurani to try again.', 'افتح قرآني لإعادة المحاولة.'),
  'listeningChannel': ('Listening', 'الاستماع'),

  // Player
  'playOffline': ('You’re offline, and this surah isn’t downloaded.', 'أنت غير متصل، وهذه السورة غير منزّلة.'),
  'playMissing': ('This download is no longer on your device. Connect to play or download it again.', 'لم يعد هذا التنزيل على جهازك. اتصل بالإنترنت لتشغيله أو تنزيله من جديد.'),
  'playingOffline': ('Playing from this device', 'من هذا الجهاز'),
  'back10': ('Back 10 seconds', 'رجوع ١٠ ثوانٍ'),
  'forward10': ('Forward 10 seconds', 'تقدم ١٠ ثوانٍ'),

  // Reading
  'textOffline': ('This surah’s text isn’t on your device yet. Connect once to fetch it.', 'نص هذه السورة ليس على جهازك بعد. اتصل مرة واحدة لجلبه.'),
  'editNoteShort': ('Edit the note', 'عدّل الملاحظة'),
  'follow': ('Follow along', 'تتبّع التلاوة'),
  'searchNeedsNet': ('Searching the words of verses needs a connection.', 'البحث في كلمات الآيات يحتاج إلى اتصال.'),

  // Settings
  'downloading2': ('Downloading', 'التنزيل'),
  'wifiOnly': ('Download only over Wi-Fi', 'التنزيل عبر الواي فاي فقط'),
  'keepText': ('Keep the whole Qur’an text on this device', 'احتفظ بنص القرآن كاملًا على هذا الجهاز'),
  'keepTextBody': ('About 3 MB, for reading with no internet.', 'نحو ٣ ميغابايت للقراءة دون إنترنت.'),
  'textKept': ('{n} of 114 surahs can be read offline', '{n} من ١١٤ سورة يمكن قراءتها دون إنترنت'),
  'about': ('About', 'عن التطبيق'),
  'photoCredits': ('Reciter photos come from Wikimedia Commons. Each reciter’s page names the photographer and licence.', 'صور القرّاء من ويكيميديا كومنز، وتذكر صفحة كل قارئ المصوّر والرخصة.'),
  'privacy': ('Privacy policy', 'سياسة الخصوصية'),
  'licences': ('Software and font licences', 'رخص البرمجيات والخطوط'),
  'version': ('Version {v}', 'الإصدار {v}'),

  // Account
  'mailOpensSite': ('The link opens the Qurani website. When you’re done there, come back and sign in.', 'يفتح الرابط موقع قرآني. عند الانتهاء ارجع إلى هنا وسجّل الدخول.'),
  'accountsOffApp': ('Accounts aren’t set up in this version. Everything else works without one.', 'الحسابات غير مفعّلة في هذه النسخة، وكل شيء آخر يعمل بدونها.'),
  'syncNow': ('Sync now', 'مزامنة الآن'),
  'synced': ('Up to date', 'تمت المزامنة'),
  'syncFailed': ('Couldn’t reach your account. Your changes are safe on this device.', 'تعذر الوصول إلى حسابك. تغييراتك محفوظة على هذا الجهاز.'),
  'signedIn': ('Signed in', 'تم تسجيل الدخول'),
  'showPassword': ('Show password', 'إظهار كلمة المرور'),
  'hidePassword': ('Hide password', 'إخفاء كلمة المرور'),
  'watchLive': ('Play', 'تشغيل'),
  'liveOffline': ('The live streams need a connection.', 'يحتاج البث المباشر إلى اتصال.'),
};

/// The site speaks of "this site" and its pages in a few places; here it is an app.
const _instead = <String, (String, String)>{
  'err_mailOff': ('Email can’t be sent yet, so new accounts have to wait.', 'لا يمكن إرسال البريد بعد، لذا لا يمكن إنشاء حسابات جديدة الآن.'),
  'savedHere': ('Saved on this device. Sign in to have it everywhere.', 'محفوظة على هذا الجهاز. سجّل الدخول لتجدها على كل أجهزتك.'),
};

/// Every word and number of the interface in one language.
class Words {
  const Words(this.lang);
  final String lang;
  bool get arabic => lang == 'ar';

  static final _words = {...siteStrings, ..._appStrings, ..._instead};
  static Iterable<String> get keys => _words.keys;

  /// `{name}` marks a value filled in later. Whole numbers are written in the language's digits.
  String call(String key, [Map<String, Object?> values = const {}]) {
    final pair = _words[key];
    assert(pair != null, 'No words for "$key"');
    final text = pair == null ? key : (arabic ? pair.$2 : pair.$1);
    if (values.isEmpty) return text;
    return text.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => switch (values[m[1]]) { final num n => number(n), final v => '${v ?? ''}' });
  }

  static final _format = NumberFormat.decimalPattern('en');
  String number(num n) => digits(_format.format(n)).replaceAll(',', arabic ? '٬' : ',');

  /// Clock digits follow the language too: 1:05 / ١:٠٥
  String digits(String s) => !arabic ? s : s.replaceAllMapped(RegExp('[0-9]'), (m) => String.fromCharCode(0x660 + int.parse(m[0]!))).replaceAll('.', '٫');

  String size(int bytes) {
    const units = [('KB', 'كيلوبايت'), ('MB', 'ميغابايت'), ('GB', 'غيغابايت')];
    var value = bytes / 1000, unit = 0;
    while (value >= 1000 && unit < 2) {
      value /= 1000;
      unit++;
    }
    final text = unit == 2 || value < 10 && unit > 0 ? value.toStringAsFixed(1) : '${value.round()}';
    return '${digits(text)} ${arabic ? units[unit].$2 : units[unit].$1}';
  }

  String date(String day, {bool year = false}) {
    final d = DateTime.parse('${day.substring(0, 10)}T12:00:00');
    final f = year ? DateFormat.yMMMMd(arabic ? 'ar' : 'en') : DateFormat(arabic ? 'd MMMM' : 'MMMM d', arabic ? 'ar' : 'en');
    return digits(f.format(d));
  }

  String join(Iterable<String> facts) => facts.where((f) => f.isNotEmpty).join(this('comma'));
}

extension WordsOf on BuildContext {
  /// The words in the chosen language; the widget is rebuilt when the language changes.
  Words get t => Words(Localizations.localeOf(this).languageCode == 'ar' ? 'ar' : 'eng');

  /// The same without listening, for use in callbacks.
  Words get words => Words(read<Settings>().lang);
}

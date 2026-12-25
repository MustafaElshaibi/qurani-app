import 'package:material_ui/material_ui.dart';

import '../domain/quran.dart';
import 'store.dart';

/// Choices the person made. The first group follows the account, as on the website; the second
/// belongs to this device alone.
class Settings extends ChangeNotifier {
  Settings(this._store, {required String deviceLanguage}) : _data = {..._defaults, 'lang': deviceLanguage.toLowerCase().startsWith('ar') ? 'ar' : 'eng'} {
    if (_store.read(_file) case final Map saved) _data.addAll(saved.cast());
  }

  static const _file = 'state/settings.json';
  static const synced = ['lang', 'theme', 'verseSize', 'reading', 'layout', 'autoplay', 'rate', 'reciter', 'lastRead'];
  static const _defaults = <String, dynamic>{
    'theme': 'system',
    'verseSize': 32,
    'reading': null,
    'layout': null,
    'autoplay': true,
    'rate': 1,
    'reciter': null,
    'lastRead': null,
    'wifiOnly': true,
    'keepText': true,
  };
  static const minSize = 24, maxSize = 56, sizeStep = 4;

  final Store _store;
  final Map<String, dynamic> _data;

  String get lang => _data['lang'] == 'ar' ? 'ar' : 'eng';
  bool get isArabic => lang == 'ar';
  Locale get locale => Locale(isArabic ? 'ar' : 'en');
  ThemeMode get theme => switch (_data['theme']) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system };
  double get verseSize => ((_data['verseSize'] as num?) ?? 32).toDouble().clamp(minSize, maxSize).toDouble();

  String? get chosenReading => _data['reading'] as String?;

  /// What stands under each verse; it follows the language until someone chooses.
  String get reading => chosenReading ?? Reading.forLanguage(isArabic);

  /// "verses" or "pages".
  String get layout => (_data['layout'] as String?) ?? (isArabic ? 'pages' : 'verses');
  bool get autoplay => _data['autoplay'] != false;
  double get rate => ((_data['rate'] as num?) ?? 1).toDouble().clamp(0.5, 2).toDouble();
  ({int reciter, int? moshaf})? get chosenReciter => switch (_data['reciter']) {
    {'reciterId': final num r} => (reciter: r.toInt(), moshaf: (_data['reciter']['moshafId'] as num?)?.toInt()),
    _ => null,
  };
  ({int surah, int verse})? get lastRead => switch (_data['lastRead']) {
    {'surah': final num s, 'verse': final num v} => (surah: s.toInt(), verse: v.toInt()),
    _ => null,
  };

  /// Only on this device.
  bool get wifiOnly => _data['wifiOnly'] != false;
  bool get keepText => _data['keepText'] != false;

  Map<String, dynamic> get forAccount => {for (final k in synced) k: _data[k]};

  void set(Map<String, dynamic> change) {
    _data.addAll(change);
    _store.write(_file, _data);
    notifyListeners();
  }

  void chooseReciter(int reciter, [int? moshaf]) => set({'reciter': {'reciterId': reciter, 'moshafId': moshaf}});
}

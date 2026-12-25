/// Where the app gets its data. The addresses can be changed for tests with --dart-define.
class AppConfig {
  const AppConfig({
    this.mp3quran = const String.fromEnvironment('MP3QURAN_V3', defaultValue: 'https://mp3quran.net/api/v3'),
    this.timings = const String.fromEnvironment('MP3QURAN_V4', defaultValue: 'https://api.mp3quran.net/v4'),
    this.quranpedia = const String.fromEnvironment('QURANPEDIA', defaultValue: 'https://api.quranpedia.net/v2'),
    this.supabaseUrl = const String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://mhewgklfwcwrupwmeihl.supabase.co'),
    this.supabaseKey = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY', defaultValue: 'sb_publishable_0_j8Uv-e9hxoUljnvkA8VA_LjS6xyIb'),
    this.site = const String.fromEnvironment('SITE_URL', defaultValue: 'https://quran.elshaibi.com'),
  });

  /// Reciters, recordings and live streams.
  final String mp3quran;

  /// When each verse and word is recited, and the second address of each recording.
  final String timings;

  /// Qur'an text, translations, tafsir and verse search.
  final String quranpedia;

  /// The site's own database: accounts, saved data and reciter photos. Only the publishable key
  /// may stand here. It is meant to be seen; the database's rules decide what it can reach.
  final String supabaseUrl;
  final String supabaseKey;

  /// The website, where the link in a password email leads.
  final String site;

  /// What the app and the site do with people's data. Google Play wants it within reach in the app too.
  String get privacy => '$site/privacy';

  bool get accountsEnabled => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}

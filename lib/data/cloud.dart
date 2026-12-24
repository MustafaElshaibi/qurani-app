import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../domain/sync.dart';

typedef Session = ({String userId, String email, String createdAt});
typedef Profile = ({String name, String? avatarPath, String? avatarUrl});

/// Why something about the account didn't work, named as the words for it are.
class CloudException implements Exception {
  const CloudException(this.reason);
  final String reason;
}

/// The account's side of things. The database's own rules allow nobody but the signed-in person
/// to see or change their rows, whatever is asked here.
abstract interface class Cloud {
  Session? get session;
  Stream<Session?> get sessions;
  Future<void> signIn(String email, String password);

  /// Answers whether the person is signed in already, or must open a mail first.
  Future<bool> register(String name, String email, String password);
  Future<void> sendReset(String email);
  Future<void> changePassword(String password);
  Future<void> signOut();
  Future<void> deleteAccount();

  Future<Profile> profile();
  Future<void> rename(String name);
  Future<void> changePhoto(Uint8List image, String extension, {String? replaces});

  Future<List<Row>> pull(String table, List<String> order);
  Future<void> push(String table, List<Row> rows);
  Future<void> drop(String table, List<String> id, List<Row> rows);
}

class SupabaseCloud implements Cloud {
  SupabaseCloud._(this._site);
  final String _site;

  static Future<SupabaseCloud> start(AppConfig config) async {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseKey,
      debug: false,
      // The links in the mails open the website, which finishes them there.
      authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.implicit, detectSessionInUri: false),
    );
    return SupabaseCloud._(config.site);
  }

  SupabaseClient get _db => Supabase.instance.client;
  static const _page = 1000; // the most rows one request returns

  Session? _of(User? u) => u == null ? null : (userId: u.id, email: u.email ?? '', createdAt: u.createdAt);

  @override
  Session? get session => _of(_db.auth.currentUser);
  @override
  Stream<Session?> get sessions => _db.auth.onAuthStateChange.map((e) => _of(e.session?.user)).handleError((Object _) {});

  static const _known = {
    'invalid_credentials': 'badLogin',
    'email_not_confirmed': 'notConfirmed',
    'email_exists': 'emailTaken',
    'user_already_exists': 'emailTaken',
    'email_address_invalid': 'badEmail',
    'validation_failed': 'badEmail',
    'email_address_not_authorized': 'mailOff',
    'weak_password': 'weakPassword',
    'same_password': 'samePassword',
    'over_request_rate_limit': 'tooMany',
    'over_email_send_rate_limit': 'tooMany',
    'signup_disabled': 'signUpOff',
  };

  Future<T> _try<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AuthRetryableFetchException {
      throw const CloudException('offline');
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('not authorized')) throw const CloudException('mailOff');
      throw CloudException(_known[e.code] ?? 'generic');
    } on ClientException {
      throw const CloudException('offline');
    } on IOException {
      throw const CloudException('offline');
    } on TimeoutException {
      throw const CloudException('offline');
    } on Exception {
      throw const CloudException('generic');
    }
  }

  @override
  Future<void> signIn(String email, String password) => _try(() => _db.auth.signInWithPassword(email: email, password: password));

  @override
  Future<bool> register(String name, String email, String password) =>
      _try(() async => (await _db.auth.signUp(email: email, password: password, data: {'full_name': name}, emailRedirectTo: '$_site/')).session != null);

  @override
  Future<void> sendReset(String email) => _try(() => _db.auth.resetPasswordForEmail(email, redirectTo: '$_site/reset-password'));
  @override
  Future<void> changePassword(String password) => _try(() => _db.auth.updateUser(UserAttributes(password: password)));
  @override
  Future<void> signOut() => _try(() => _db.auth.signOut(scope: SignOutScope.local));

  @override
  Future<void> deleteAccount() => _try(() async {
    await _db.functions.invoke('delete-account', method: HttpMethod.post);
    await _db.auth.signOut(scope: SignOutScope.local).catchError((Object _) {});
  });

  String get _me => _db.auth.currentUser?.id ?? (throw const CloudException('generic'));

  @override
  Future<Profile> profile() => _try(() async {
    final row = await _db.from('profiles').select('display_name, avatar_path').eq('id', _me).maybeSingle();
    final path = row?['avatar_path'] as String?;
    String? url;
    if (path != null) {
      try {
        url = await _db.storage.from('avatars').createSignedUrl(path, 24 * 60 * 60);
      } on StorageException {
        // The letter stands in for the photo.
      }
    }
    return (name: '${row?['display_name'] ?? ''}', avatarPath: path, avatarUrl: url);
  });

  @override
  Future<void> rename(String name) => _try(() => _db.from('profiles').update({'display_name': name}).eq('id', _me));

  @override
  Future<void> changePhoto(Uint8List image, String extension, {String? replaces}) => _try(() async {
    final files = _db.storage.from('avatars');
    final path = '$_me/${DateTime.now().millisecondsSinceEpoch}.$extension';
    final type = switch (extension) { 'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg' };
    await files.uploadBinary(path, image, fileOptions: FileOptions(contentType: type));
    await _db.from('profiles').update({'avatar_path': path}).eq('id', _me);
    if (replaces != null) await files.remove([replaces]).then<void>((_) {}, onError: (_) {});
  });

  @override
  Future<List<Row>> pull(String table, List<String> order) => _try(() async {
    final all = <Row>[];
    for (var from = 0; ; from += _page) {
      PostgrestTransformBuilder<PostgrestList> ask = _db.from(table).select().range(from, from + _page - 1);
      for (final column in order) {
        ask = ask.order(column, ascending: true);
      }
      final page = await ask;
      all.addAll([for (final r in page) {...r}..remove('user_id')]);
      if (page.length < _page) return all;
    }
  });

  @override
  Future<void> push(String table, List<Row> rows) => _try(() async {
    final me = _me;
    await _db.from(table).upsert([for (final r in rows) {...r, 'user_id': me}]);
  });

  @override
  Future<void> drop(String table, List<String> id, List<Row> rows) => _try(() async {
    if (id.isEmpty) {
      await _db.from(table).delete().eq('user_id', _me);
    } else if (id.length == 1) {
      await _db.from(table).delete().inFilter(id[0], [for (final r in rows) r[id[0]]]);
    } else {
      for (final group in {for (final r in rows) r[id[0]] as Object}) {
        await _db.from(table).delete().eq(id[0], group).inFilter(id[1], [for (final r in rows) if (r[id[0]] == group) r[id[1]]]);
      }
    }
  });
}

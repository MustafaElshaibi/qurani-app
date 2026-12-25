import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/account.dart';
import '../../data/cloud.dart';
import '../../data/content.dart';
import '../../data/library.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'reciters.dart' show openLink;
import 'surah.dart' show BackArrow;

bool validEmail(String s) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s);
bool strongPassword(String p) => p.length >= 8 && RegExp('[a-z]').hasMatch(p) && RegExp('[A-Z]').hasMatch(p) && RegExp(r'\d').hasMatch(p) && RegExp('[^A-Za-z0-9]').hasMatch(p);

/// Sign-in for those who are out, their account for those who are in.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.t, account = context.watch<Account>();
    return Scaffold(
      appBar: AppBar(leading: const BackArrow(), title: Text(t('account'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          ContentWidth(width: 460, child: !account.enabled ? Message(text: t('accountsOffApp')) : (account.user == null ? const _SignIn() : _Profile(account.user!))),
        ],
      ),
    );
  }
}

enum _Step { signIn, register, forgot, inbox, resetSent }

class _SignIn extends StatefulWidget {
  const _SignIn();
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  var _step = _Step.signIn;
  final _name = TextEditingController(), _email = TextEditingController(), _password = TextEditingController(), _again = TextEditingController();
  Map<String, String> _errors = const {};
  String? _failure;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(_Step step) => setState(() {
    _step = step;
    _errors = const {};
    _failure = null;
    _password.clear();
    _again.clear();
  });

  Future<void> _submit() async {
    final t = context.words, cloud = context.read<Account>().cloud!;
    final email = _email.text.trim(), password = _password.text;
    final errors = <String, String>{
      if (!validEmail(email)) 'email': t('err_badEmail'),
      if (_step == _Step.register) ...{
        if (_name.text.trim().isEmpty) 'name': t('nameNeeded'),
        if (!strongPassword(password)) 'password': t('passwordRule'),
        if (password != _again.text) 'again': t('passwordMismatch'),
      },
    };
    setState(() {
      _errors = errors;
      _failure = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      switch (_step) {
        case _Step.signIn:
          await cloud.signIn(email, password);
          if (mounted) toast(context, t('signedIn'));
        case _Step.register:
          final signedIn = await cloud.register(_name.text.trim(), email, password);
          if (mounted && !signedIn) _go(_Step.inbox);
        case _Step.forgot:
          await cloud.sendReset(email);
          if (mounted) _go(_Step.resetSent);
        case _Step.inbox || _Step.resetSent:
          break;
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _failure = t('err_${e.reason}'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    Widget head(String title, String? intro) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(title, style: context.type.headlineMedium), if (intro != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(intro, style: context.type.bodyMedium!.copyWith(color: i.muted)))],
    );
    Widget link(String text, _Step to) => Align(alignment: AlignmentDirectional.centerStart, child: TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => _go(to), child: Text(text)));

    if (_step == _Step.inbox || _step == _Step.resetSent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          head(t('checkInbox'), null),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: i.sunken, borderRadius: BorderRadius.circular(14)),
            child: Text('${_step == _Step.inbox ? t('confirmSent', {'email': _email.text.trim()}) : t('resetSent')}\n\n${t('mailOpensSite')}', style: context.type.bodyLarge),
          ),
          PillButton(label: t('signIn'), onPressed: () => _go(_Step.signIn)),
        ],
      );
    }
    final registering = _step == _Step.register, forgot = _step == _Step.forgot;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          head(t(forgot ? 'resetTitle' : registering ? 'register' : 'signIn'), t(forgot ? 'resetIntro' : 'signInIntro')),
          if (registering) TextField(controller: _name, maxLength: 60, autofillHints: const [AutofillHints.name], textInputAction: TextInputAction.next, decoration: InputDecoration(labelText: t('yourName'), errorText: _errors['name'], counterText: '')),
          TextField(
            key: const ValueKey('email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textDirection: TextDirection.ltr,
            autofillHints: const [AutofillHints.email],
            textInputAction: forgot ? TextInputAction.done : TextInputAction.next,
            onSubmitted: forgot ? (_) => _submit() : null,
            decoration: InputDecoration(labelText: t('email'), errorText: _errors['email']),
          ),
          if (!forgot)
            PasswordField(
              key: const ValueKey('password'),
              controller: _password,
              label: t('password'),
              error: _errors['password'],
              hint: registering ? t('passwordRule') : null,
              fresh: registering,
              onSubmitted: registering ? null : _submit,
            ),
          if (registering) PasswordField(controller: _again, label: t('confirmPassword'), error: _errors['again'], fresh: true, onSubmitted: _submit),
          if (_failure != null) Semantics(liveRegion: true, child: Text(_failure!, style: context.type.bodyMedium!.copyWith(color: i.danger))),
          PillButton(label: t(forgot ? 'resetSend' : registering ? 'register' : 'signIn'), busy: _busy, onPressed: _submit),
          if (_step == _Step.signIn) ...[link(t('forgot'), _Step.forgot), const Divider(), link('${t('noAccount')} ${t('register')}', _Step.register)] else link('${registering ? '${t('haveAccount')} ' : ''}${t('signIn')}', _Step.signIn),
          if (registering)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => openLink(context, context.read<Content>().api.config.privacy), child: Text(t('privacy'))),
            ),
        ],
      ),
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.error, this.hint, this.fresh = false, this.onSubmitted});
  final TextEditingController controller;
  final String label;
  final String? error, hint;
  final bool fresh;
  final VoidCallback? onSubmitted;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;
  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    obscureText: !_shown,
    enableSuggestions: false,
    autocorrect: false,
    textDirection: TextDirection.ltr,
    autofillHints: [widget.fresh ? AutofillHints.newPassword : AutofillHints.password],
    onSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
    decoration: InputDecoration(
      labelText: widget.label,
      errorText: widget.error,
      helperText: widget.hint,
      suffixIcon: RoundButton(icon: _shown ? Ph.eyeSlash : Ph.eye, label: context.t(_shown ? 'hidePassword' : 'showPassword'), color: context.inks.muted, onPressed: () => setState(() => _shown = !_shown)),
    ),
  );
}

class _Profile extends StatefulWidget {
  const _Profile(this.user);
  final User user;
  @override
  State<_Profile> createState() => _ProfileState();
}

class _ProfileState extends State<_Profile> {
  late final _name = TextEditingController(text: widget.user.name);
  bool _busy = false;

  @override
  void didUpdateWidget(_Profile old) {
    super.didUpdateWidget(old);
    if (old.user.name != widget.user.name) _name.text = widget.user.name;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Runs one change at a time and says so when it doesn't get through.
  Future<void> _run(Future<bool> Function() job, {required String failure, String? done}) async {
    final t = context.words;
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await job();
    } on Exception {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok || done != null) toast(context, t(ok ? done! : failure));
  }

  Future<void> _changePhoto(Account account) async {
    final t = context.words;
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 320, maxHeight: 320, imageQuality: 85, requestFullMetadata: false);
    } on Exception {
      if (mounted) toast(context, t('photoFailed'));
      return;
    }
    if (file == null) return;
    final picked = file;
    await _run(() async {
      final bytes = await picked.readAsBytes();
      final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final webp = bytes.length > 12 && bytes[8] == 0x57 && bytes[9] == 0x45;
      await account.cloud!.changePhoto(bytes, png ? 'png' : webp ? 'webp' : 'jpg', replaces: widget.user.avatarPath);
      await account.refreshProfile();
      return true;
    }, failure: 'photoFailed', done: 'saved');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, account = context.watch<Account>(), library = context.watch<Library>(), u = widget.user;
    Widget fact(String label, String value) => Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i.line))),
      child: Row(
        children: [
          Text(label, style: context.type.bodyMedium!.copyWith(color: i.muted)),
          const SizedBox(width: 16),
          Expanded(child: Text(value, textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.titleMedium)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Semantics(
              button: true,
              label: t('changePhoto'),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _busy ? null : () => _changePhoto(account),
                child: Stack(
                  children: [
                    Avatar(id: 0, name: u.name.isEmpty ? u.email : u.name, url: u.avatarUrl, size: 84),
                    PositionedDirectional(end: 0, bottom: 0, child: CircleAvatar(radius: 15, backgroundColor: i.accent, child: Icon(Ph.camera, size: 16, color: i.onAccent))),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(child: TextField(controller: _name, maxLength: 60, decoration: InputDecoration(labelText: t('yourName'), counterText: ''))),
            const SizedBox(width: 8),
            PillButton(
              label: t('save'),
              look: Look.quiet,
              busy: _busy,
              onPressed: () {
                final name = _name.text.trim();
                if (name.isEmpty || name == u.name) return;
                _run(() async {
                  await account.cloud!.rename(name);
                  await account.refreshProfile();
                  return true;
                }, failure: 'notSaved', done: 'saved');
              },
            ),
          ],
        ),
        const SizedBox(height: 18),
        fact(t('email'), u.email),
        if (u.createdAt.length >= 10) fact(t('joined'), t.date(u.createdAt, year: true)),
        fact(t('savedCount'), t.number(library.favorites.length)),
        fact(t('libraryCount'), t.number(library.playlists.length)),
        fact(t('savedVerses'), t.number(library.notes.length)),
        fact(t('knownByHeart'), t('verseCount', {'n': library.versesKnown})),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillButton(label: t('syncNow'), icon: Ph.arrowClockwise, look: Look.quiet, busy: account.syncing, onPressed: () => _run(account.sync, failure: 'syncFailed', done: 'synced')),
            PillButton(label: t('changePassword'), look: Look.quiet, busy: _busy, onPressed: () => showDialog<void>(context: context, builder: (_) => _NewPassword(account.cloud!))),
            PillButton(label: t('signOut'), look: Look.quiet, busy: _busy, onPressed: () => _run(account.signOut, failure: 'signOutFailed')),
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (await confirm(context, title: t('deleteAccountAsk'), body: t('deleteAccountBody'), action: t('deleteAccount'), danger: true)) await _run(account.delete, failure: 'deleteFailed');
                    },
              child: Text(t('deleteAccount'), style: TextStyle(color: i.danger)),
            ),
          ],
        ),
      ],
    );
  }
}

class _NewPassword extends StatefulWidget {
  const _NewPassword(this.cloud);
  final Cloud cloud;
  @override
  State<_NewPassword> createState() => _NewPasswordState();
}

class _NewPasswordState extends State<_NewPassword> {
  final _password = TextEditingController(), _again = TextEditingController();
  String? _weak, _different, _failure;
  bool _busy = false;
  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = context.words;
    setState(() {
      _weak = strongPassword(_password.text) ? null : t('passwordRule');
      _different = _password.text == _again.text ? null : t('passwordMismatch');
      _failure = null;
    });
    if (_weak != null || _different != null) return;
    setState(() => _busy = true);
    try {
      await widget.cloud.changePassword(_password.text);
      if (!mounted) return;
      toast(context, t('passwordChanged'));
      Navigator.pop(context);
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _failure = t('err_${e.reason}');
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(t('changePassword'), style: context.type.titleLarge),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          PasswordField(controller: _password, label: t('newPassword'), error: _weak, hint: t('passwordRule'), fresh: true),
          PasswordField(controller: _again, label: t('confirmPassword'), error: _different, fresh: true, onSubmitted: _save),
          if (_failure != null) Text(_failure!, style: context.type.bodyMedium!.copyWith(color: context.inks.danger)),
        ],
      ),
      actions: [PillButton(label: t('cancel'), look: Look.quiet, onPressed: () => Navigator.pop(context)), PillButton(label: t('save'), busy: _busy, onPressed: _save)],
    );
  }
}

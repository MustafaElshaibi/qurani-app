// The stand-in from the tests as a real server, for trying the app on an emulator:
//   dart run tool/stand_in_server.dart [port] [address the app uses, e.g. http://10.0.2.2:8787]
// It can be told to misbehave: /control?rate=20000 (bytes a second), /control?gone=basit,
// /control?broken=…, /control?captive=…, /control?reciters=2, /control?reset=1
import 'dart:io';

import '../test/support/stand_in.dart';

Future<void> main(List<String> args) async {
  final port = args.isEmpty ? 8787 : int.parse(args[0]);
  final stand = StandIn(base: args.length > 1 ? args[1] : 'http://10.0.2.2:$port');
  var rate = 0;
  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln('Stand-in on $port for ${stand.base}');
  await for (final r in server) {
    () async {
      final bytes = [await for (final part in r) ...part];
      final q = r.uri.queryParameters;
      if (r.uri.path == '/control') {
        if (q.containsKey('reset')) {
          rate = 0;
          stand.gone.clear();
          stand.broken.clear();
          stand.captive.clear();
          stand.extraReciters = 0;
        }
        rate = int.parse(q['rate'] ?? '$rate');
        if (q['gone'] case final String s) stand.gone.add(s);
        if (q['broken'] case final String s) stand.broken.add(s);
        if (q['captive'] case final String s) stand.captive.add(s);
        stand.extraReciters = int.parse(q['reciters'] ?? '${stand.extraReciters}');
        r.response.write('ok');
        return r.response.close();
      }
      final headers = <String, String>{};
      r.headers.forEach((k, v) => headers[k] = v.join(','));
      final a = stand.answer(r.method, r.uri, headers, bytes);
      stdout.writeln('${DateTime.now().toIso8601String().substring(11, 23)} ${r.method} ${r.uri} ${headers['range'] ?? ''} -> ${a.status}');
      final audio = a.type == 'audio/mpeg';
      var body = a.body;
      r.response.statusCode = a.status;
      r.response.headers.set('content-type', a.type);
      if (audio) {
        r.response.headers
          ..set('accept-ranges', 'bytes')
          ..set('etag', '"tone"');
        final range = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(headers['range'] ?? '');
        if (range != null) {
          final from = int.parse(range[1]!), to = range[2]!.isEmpty ? body.length - 1 : int.parse(range[2]!);
          r.response.statusCode = 206;
          r.response.headers.set('content-range', 'bytes $from-$to/${body.length}');
          body = body.sublist(from, to + 1);
        }
      }
      r.response.contentLength = a.status == 204 ? 0 : body.length;
      if (r.method != 'HEAD' && a.status != 204) {
        if (audio && rate > 0) {
          r.response.bufferOutput = false;
          for (var i = 0; i < body.length; i += rate ~/ 4) {
            r.response.add(body.sublist(i, i + rate ~/ 4 > body.length ? body.length : i + rate ~/ 4));
            await r.response.flush();
            await Future<void>.delayed(const Duration(milliseconds: 250));
          }
        } else {
          r.response.add(body);
        }
      }
      return r.response.close();
    }().catchError((Object e) {
      stderr.writeln('$e');
      return null;
    });
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Small JSON files on the device. A file is written beside the old one and then swapped in, so
/// closing the app in the middle never leaves half a file.
class Store {
  Store(this.root);
  final Directory root;

  /// What must not be lost: settings, libraries, notes, the list of downloads.
  Directory get state => Directory(p.join(root.path, 'state'));

  /// What can be fetched again: lists, texts, times, photos.
  Directory get cache => Directory(p.join(root.path, 'content'));

  final _pending = <String, Future<void>>{};

  File _file(String name) => File(p.join(root.path, name));

  Object? read(String name) {
    try {
      return jsonDecode(_file(name).readAsStringSync());
    } on Exception {
      return null; // not there yet, or not readable: start from nothing
    }
  }

  Future<Object?> load(String name) async {
    try {
      return jsonDecode(await _file(name).readAsString());
    } on Exception {
      return null;
    }
  }

  /// One write at a time for each file, in the order they were asked for. A full disk only costs
  /// this copy: what is on screen stays, and the next change tries again.
  Future<void> write(String name, Object? value) {
    final text = jsonEncode(value);
    final job = (_pending[name] ?? Future.value()).then((_) => _write(name, utf8.encode(text)));
    _pending[name] = job;
    return job.whenComplete(() {
      if (identical(_pending[name], job)) _pending.remove(name);
    });
  }

  Future<void> writeBytes(String name, List<int> bytes) => _write(name, bytes);

  Future<void> _write(String name, List<int> bytes) async {
    final file = _file(name), next = File('${file.path}.new');
    try {
      await file.parent.create(recursive: true);
      await next.writeAsBytes(bytes, flush: true);
      await next.rename(file.path);
    } on FileSystemException {
      try {
        if (next.existsSync()) await next.delete();
      } on FileSystemException {
        // Nothing more to tidy.
      }
    }
  }

  File file(String name) => _file(name);
  bool has(String name) => _file(name).existsSync();
  DateTime? changedAt(String name) {
    final f = _file(name);
    return f.existsSync() ? f.lastModifiedSync() : null;
  }

  /// Waits for everything on its way to the disk.
  Future<void> settled() => Future.wait([..._pending.values]);
}

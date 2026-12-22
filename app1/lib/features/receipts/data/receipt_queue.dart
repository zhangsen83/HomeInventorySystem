import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Receipt photos taken with no signal, kept on this phone until they are read.
/// NFR8: a photo is deleted as soon as the server has read it.
abstract class ReceiptQueue {
  Future<List<String>> ids();
  Future<Uint8List> read(String id);
  Future<String> add(Uint8List jpeg);
  Future<void> remove(String id);
}

class MemoryReceiptQueue implements ReceiptQueue {
  final _items = <String, Uint8List>{};
  int _n = 0;

  @override
  Future<List<String>> ids() async => _items.keys.toList();
  @override
  Future<Uint8List> read(String id) async => _items[id]!;
  @override
  Future<String> add(Uint8List jpeg) async {
    final id = 'q${_n++}';
    _items[id] = jpeg;
    return id;
  }
  @override
  Future<void> remove(String id) async => _items.remove(id);
}

/// App-private files (not the photo gallery). The web has no such folder: it keeps them in memory.
class FileReceiptQueue implements ReceiptQueue {
  final _memory = MemoryReceiptQueue();

  Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationSupportDirectory()).path}/pending_receipts');
    return d.create(recursive: true);
  }

  @override
  Future<List<String>> ids() async {
    if (kIsWeb) return _memory.ids();
    final files = (await _dir()).listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return [for (final f in files) f.uri.pathSegments.last];
  }

  @override
  Future<Uint8List> read(String id) async =>
      kIsWeb ? _memory.read(id) : File('${(await _dir()).path}/$id').readAsBytes();

  @override
  Future<String> add(Uint8List jpeg) async {
    if (kIsWeb) return _memory.add(jpeg);
    final id = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File('${(await _dir()).path}/$id').writeAsBytes(jpeg, flush: true);
    return id;
  }

  @override
  Future<void> remove(String id) async {
    if (kIsWeb) return _memory.remove(id);
    final f = File('${(await _dir()).path}/$id');
    if (await f.exists()) await f.delete();
  }
}

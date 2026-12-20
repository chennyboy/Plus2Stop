import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

class RenderResult {
  final Map<String, dynamic> info;
  final Uint8List data;
  RenderResult(this.info, this.data);
  int get width => info['width'] as int;
  int get height => info['height'] as int;
  List<List<int>> get histogram => [
    for (final row in info['histogram'] ?? []) List<int>.from(row),
  ];
}

/// The engine sends variable length JSON and unescaped binary in the same stream.
/// Keep trailing bytes across boundaries: a single read may contain both.
class EngineStream {
  final StreamIterator<List<int>> _source;
  EngineStream(Stream<List<int>> input) : _source = StreamIterator(input);
  List<int> _buffer = const [];
  int _at = 0;
  Future<void> _fill() async {
    while (_at == _buffer.length) {
      if (!await _source.moveNext()) {
        throw const ProcessException(
          'plus2stop_engine',
          [],
          'Image worker stopped',
        );
      }
      _buffer = _source.current;
      _at = 0;
    }
  }

  Future<RenderResult> read() async {
    final header = BytesBuilder(copy: false);
    while (true) {
      await _fill();
      final end = _buffer.indexOf(10, _at);
      header.add(_buffer.sublist(_at, end < 0 ? _buffer.length : end));
      if (header.length > 1024 * 1024) {
        throw const FormatException('Invalid image header');
      }
      _at = end < 0 ? _buffer.length : end + 1;
      if (end >= 0) break;
    }
    final meta =
        jsonDecode(utf8.decode(header.takeBytes())) as Map<String, dynamic>;
    final length = (meta['bytes'] ?? 0) as int;
    if (length < 0 || length > 512 * 1024 * 1024) {
      throw const FormatException('Invalid preview size');
    }
    final body = Uint8List(length);
    for (var i = 0; i < length;) {
      await _fill();
      final count = (length - i).clamp(0, _buffer.length - _at);
      body.setRange(i, i + count, _buffer, _at);
      _at += count;
      i += count;
    }
    return RenderResult(meta, body);
  }

  Future<void> cancel() => _source.cancel();
}

class ImageWorker {
  static String get binaryName =>
      Platform.isWindows ? 'plus2stop_engine.exe' : 'plus2stop_engine';
  final String executable;
  ImageWorker({String? path, this.idleTimeout})
    : executable =
          path ?? p.join(p.dirname(Platform.resolvedExecutable), binaryName);
  // The last window owns the process, including workers in modal comparison
  // routes. Track launches as well as live children: Process.start may return
  // after dispose, and kill() is not an exit acknowledgement on Windows.
  static final _active = <ImageWorker>{};
  static final _children = <Future<void>>{};
  static Future<void> stopAll() async {
    for (final worker in _active.toList()) {
      worker.dispose();
    }
    while (_children.isNotEmpty) {
      await Future.wait(_children.toList());
    }
  }

  Process? _process;
  EngineStream? _reader;
  Future<void> _tail = Future.value();
  Future<void> _flush = Future.value();
  Completer<RenderResult>? _cancel;
  bool _closed = false;
  Timer? _idle;
  int _enqueued = 0;
  final Duration? idleTimeout;

  Future<RenderResult> request(Map<String, dynamic> params) {
    if (_closed) return Future.error(StateError('Image worker closed'));
    _active.add(this);
    _idle?.cancel();
    final ticket = ++_enqueued;
    final result = Completer<RenderResult>();
    _tail = _tail.then((_) async {
      try {
        if (_closed) throw StateError('Image worker closed');
        // Process.start and pipe reads can still be awaiting Windows when the
        // window closes. Resolve the pending request and disarm its deadline
        // immediately; _exchange also kills a process that starts after close.
        final cancel = _cancel = Completer<RenderResult>();
        final response = await Future.any([
          _exchange(params),
          cancel.future,
        ]).timeout(const Duration(minutes: 4));
        if (response.info['error'] != null) {
          result.completeError(
            FormatException(response.info['error'].toString()),
          );
        } else {
          result.complete(response);
        }
      } catch (error, stack) {
        _drop();
        result.completeError(error, stack);
      } finally {
        _cancel = null;
        if (!_closed && ticket == _enqueued && idleTimeout != null) {
          _idle = Timer(idleTimeout!, _drop);
        }
      }
    });
    return result.future;
  }

  Future<RenderResult> _exchange(Map<String, dynamic> params) async {
    if (_closed) throw StateError('Image worker closed');
    if (_process == null) {
      final start = Process.start(executable, []);
      final lifetime = start.then<void>(
        (child) async {
          await child.exitCode;
        },
        // Start errors are reported to the request below.
        onError: (Object _) {},
      );
      _track(lifetime);
      final process = await start;
      if (_closed) {
        _terminate(process);
        throw StateError('Image worker closed');
      }
      _process = process;
      process.stderr.drain<void>();
      _reader = EngineStream(process.stdout);
      process.stdin.encoding = utf8;
    }
    _process!.stdin.writeln(jsonEncode(params));
    _flush = _process!.stdin.flush();
    await _flush;
    return _reader!.read();
  }

  bool get running => _process != null;

  void releaseAfterDrain() {
    final ticket = _enqueued;
    _tail = _tail.then((_) {
      if (ticket == _enqueued) _drop();
    });
  }

  static void _track(Future<void> operation) {
    _children.add(operation);
    unawaited(operation.whenComplete(() => _children.remove(operation)));
  }

  void _terminate(Process child) {
    // close() throws synchronously while a flush owns the sink. Kill first
    // to unblock backpressure, then release our end after that flush settles.
    child.kill();
    _track(_closePipe(child, _flush));
  }

  static Future<void> _closePipe(Process child, Future<void> flush) async {
    try {
      await flush;
    } catch (_) {
      // _exchange also observes this error.
    }
    try {
      await child.stdin.close();
    } on IOException {
      // The worker has already closed its end.
    }
  }

  void _drop() {
    final process = _process;
    if (process != null) _terminate(process);
    _reader?.cancel();
    _process = null;
    _reader = null;
  }

  void dispose() {
    if (_closed) return;
    _idle?.cancel();
    _closed = true;
    _active.remove(this);
    _cancel?.completeError(StateError('Image worker closed'));
    _drop();
  }
}

/// Only the current request and the latest queued state need to be rendered.
class LatestFrame<T> {
  final Future<T> Function(Map<String, dynamic>) render;
  final void Function(T, Map<String, dynamic>) display;
  final void Function(Object) failure;
  final void Function(T) discard;
  LatestFrame(this.render, this.display, this.failure, this.discard);
  Map<String, dynamic>? _pending;
  bool _running = false;
  bool get busy => _running;
  int _generation = 0;
  void invalidate() {
    _generation++;
    _pending = null;
  }

  void submit(Map<String, dynamic> request) {
    _pending = request;
    if (!_running) unawaited(_pump());
  }

  Future<void> _pump() async {
    _running = true;
    while (_pending != null) {
      final generation = _generation;
      final job = _pending!;
      _pending = null;
      try {
        final frame = await render(job);
        if (generation == _generation) {
          display(frame, job);
        } else {
          discard(frame);
        }
      } catch (error) {
        if (generation == _generation && _pending == null) failure(error);
      }
    }
    _running = false;
  }
}

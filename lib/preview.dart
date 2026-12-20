import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/scheduler.dart';
import 'package:crypto/crypto.dart';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'edits.dart';
import 'engine.dart';

typedef _Frame = ({
  ui.Image img,
  ui.Size native,
  bool sensor,
  List<List<int>> histogram,
});

class Detail {
  final ui.Rect bounds;
  final ui.Image image;
  final ui.Image? before;
  Detail(this.bounds, this.image, this.before);
  void dispose() {
    image.dispose();
    before?.dispose();
  }
}

class Preview extends ChangeNotifier {
  final ImageWorker engine;
  Preview({String? executable, ProofCache? cache})
    : engine = ImageWorker(path: executable) {
    proofs =
        cache ??
        ProofCache(_pixels, () => loading || _tiles.busy || queue.busy);
  }
  late final queue = LatestFrame<_Frame>(
    _decode,
    _show,
    _fail,
    (f) => f.img.dispose(),
  );
  late final _tiles = LatestFrame<Detail>(
    _inspect,
    (tile, _) {
      detail?.dispose();
      detail = tile;
      notifyListeners();
    },
    (e) {
      inspectionError = e.toString();
      notifyListeners();
    },
    (tile) => tile.dispose(),
  );

  late final ProofCache proofs;

  // Opt-in QA timings stop at framework frame submission, not monitor scanout.
  static final _timing = Platform.environment['PLUS2STOP_LOOK_TRACE'] == '1';
  final _timer = Stopwatch();
  String? _measure;
  void timeLook(String? event) {
    if (!_timing) return;
    _measure = event;
    _timer
      ..reset()
      ..start();
  }

  void submitted(String event) {
    if (!_timing || event != _measure) return;
    _measure = null;
    final start = _timer.elapsedMicroseconds;
    final end = Stopwatch()..start();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      stdout.writeln(
        'looks,$event,${start + end.elapsedMicroseconds},${proofs.renders},${proofs.hits},${proofs.pending},${proofs.bytes}',
      );
    });
  }

  Future<ui.Image> _pixels(Recipe request) async =>
      _image(await engine.request(request));
  Future<ui.Image> _image(RenderResult result) {
    if (result.data.length != result.width * result.height * 4) {
      throw const FormatException('Unexpected image dimensions');
    }
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      result.data,
      result.width,
      result.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  Future<_Frame> _decode(Recipe request) async {
    final result = await engine.request(request);
    return (
      img: await _image(result),
      native: ui.Size(
        (result.info['nativeWidth'] as int).toDouble(),
        (result.info['nativeHeight'] as int).toDouble(),
      ),
      histogram: result.histogram,
      sensor: result.info['sensor'] == true,
    );
  }

  String? error, inspectionError;
  ui.Image? image, original;
  ui.Size native = ui.Size.zero;
  Detail? detail;
  ui.Rect? _requested;
  Timer? _settle;
  bool loading = false, _draft = false, sensor = false;
  List<List<int>> histogram = const [];
  String _path = '', _beforeKey = '';
  Recipe? _pendingBefore, _latest;

  Future<Detail> _inspect(Recipe request) async {
    final compare = request.remove('_compare') == true;
    final bounds = request.remove('_bounds') as ui.Rect;
    final after = await _decode(request);
    try {
      final before = compare
          ? await _decode({
              ...request,
              'recipe': only(request['recipe'], geometry),
              'warnings': false,
            })
          : null;
      return Detail(bounds, after.img, before?.img);
    } catch (_) {
      after.img.dispose();
      rethrow;
    }
  }

  // Keep the last matching tile under the pointer during a pan. Only read
  // another region when the viewport leaves its overscan margin.
  void inspect(ui.Rect? visible) {
    if (visible == null ||
        loading ||
        _draft ||
        image == null ||
        image!.width == native.width && image!.height == native.height) {
      if (_requested != null) _resetDetail();
      return;
    }
    if (_requested?.intersect(visible) == visible) return;
    _settle?.cancel();
    final rect = _requested = visible
        .inflate(128)
        .intersect(ui.Offset.zero & native);
    inspectionError = null;
    _settle = Timer(const Duration(milliseconds: 55), () {
      _tiles.submit({
        ..._latest!,
        'size': 0,
        '_bounds': rect,
        '_compare': original != null,
        'region': [
          rect.left.toInt(),
          rect.top.toInt(),
          rect.width.toInt(),
          rect.height.toInt(),
        ],
      });
    });
  }

  void _resetDetail() {
    _settle?.cancel();
    _tiles.invalidate();
    detail?.dispose();
    detail = null;
    inspectionError = null;
    _requested = null;
  }

  void _fail(Object e) {
    error = e is FormatException ? e.message : e.toString();
    loading = false;
    notifyListeners();
  }

  void _show(_Frame f, Recipe job) {
    if (job['_compare'] == true) {
      original?.dispose();
      original = f.img;
    } else {
      image?.dispose();
      image = f.img;
      native = f.native;
      histogram = f.histogram;
      sensor = f.sensor;
      submitted('canvas');
    }
    error = null;
    loading = !identical(_latest, job) && job['_compare'] != true;
    if (_pendingBefore != null && identical(_latest, job)) {
      loading = true;
      queue.submit(_pendingBefore!);
      _pendingBefore = null;
    }
    notifyListeners();
  }

  void clear() {
    _measure = null;
    proofs.clear();
    queue.invalidate();
    _resetDetail();
    image?.dispose();
    original?.dispose();
    image = original = null;
    native = ui.Size.zero;
    error = null;
    histogram = const [];
    sensor = false;
    _path = _beforeKey = '';
    _pendingBefore = _latest = null;
    loading = false;
  }

  void render(
    String path,
    Recipe recipe, {
    required bool comparing,
    required bool crop,
    required int edge,
    String? digest,
    bool draft = false,
    bool warnings = false,
  }) {
    if (digest == null) {
      clear();
      error = 'Confirm this original in Catalog care before developing it.';
      return;
    }
    if (path != _path || _latest?['expected'] != digest) {
      clear();
      _path = path;
    }
    _draft = draft;
    _resetDetail();
    final data = Recipe.of(recipe);
    if (crop) data.remove('crop');
    final basic = only(data, geometry);
    final key = comparing ? jsonEncode([basic, edge]) : '';
    if (_beforeKey != key) {
      _beforeKey = key;
      queue.invalidate();
      original?.dispose();
      original = null;
      _pendingBefore = null;
    }
    if (comparing && original == null) {
      _pendingBefore = {
        'op': 'render',
        'path': path,
        'expected': digest,
        'size': edge,
        'recipe': basic,
        '_compare': true,
      };
    }
    loading = true;
    _latest = {
      'op': 'render',
      'path': path,
      'expected': digest,
      'size': draft ? 960 : edge,
      'warnings': warnings,
      'recipe': data,
    };
    queue.submit(_latest!);
  }

  @override
  void dispose() {
    clear();
    engine.dispose();
    super.dispose();
  }
}

/// Each mounted tile leases a clone. Only one proof may be inside the shared
/// worker at a time; cancelled tiles never submit the remainder of a scroll.
class ProofCache {
  ProofCache(this.render, this.canvasBusy, {this.limit = 6 * 1024 * 1024});
  final Future<ui.Image> Function(Recipe) render;
  final bool Function() canvasBusy;
  final int limit;
  final _images = <String, ui.Image>{};
  final _waiting = <Object, Future<void> Function()>{};
  int bytes = 0, _generation = 0, hits = 0, renders = 0;
  bool _running = false;
  Timer? _timer;
  static String key(Recipe request) =>
      sha256.convert(utf8.encode(jsonEncode(request))).toString();
  int get pending => _waiting.length + (_running ? 1 : 0);
  int _size(ui.Image image) => 4 * image.width * image.height;
  VoidCallback request(String key, Recipe job, ValueChanged<ui.Image?> show) {
    final ticket = Object();
    final generation = _generation;
    var active = true;
    final hit = _images.remove(key);
    if (hit != null) {
      hits++;
      _images[key] = hit;
      show(hit.clone());
    } else {
      _waiting[ticket] = () async {
        ui.Image img;
        try {
          renders++;
          img = await render(job);
        } catch (_) {
          if (active && generation == _generation) show(null);
          return;
        }
        if (!active || generation != _generation) {
          img.dispose();
          return;
        }
        show(img.clone());
        final old = _images.remove(key);
        if (old != null) {
          bytes -= _size(old);
          old.dispose();
        }
        _images[key] = img;
        bytes += _size(img);
        while (bytes > limit) {
          final drop = _images.remove(_images.keys.first)!;
          bytes -= _size(drop);
          drop.dispose();
        }
      };
      _schedule();
    }
    return () {
      active = false;
      _waiting.remove(ticket);
    };
  }

  void _schedule() {
    if (_running || _timer != null || _waiting.isEmpty) return;
    _timer = Timer(Duration(milliseconds: canvasBusy() ? 24 : 1), () async {
      _timer = null;
      if (_waiting.isEmpty) return;
      if (canvasBusy()) {
        _schedule();
        return;
      }
      _running = true;
      try {
        await _waiting.remove(_waiting.keys.first)!();
      } finally {
        _running = false;
        _schedule();
      }
    });
  }

  void clear() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _waiting.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    bytes = 0;
  }
}

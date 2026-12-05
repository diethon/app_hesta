import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../app/theme/glass_tokens.dart';
import '../../domain/device.dart';
import '../device_visuals.dart';
import 'model_snapshot_cache.dart';

/// Mô hình 3D của một thiết bị (model-viewer trong WebView, nền trong suốt).
///
/// Trạng thái thiết bị (bật/tắt, độ sáng, màu RGB, trạng thái cổng, số đo
/// cảm biến…) được đẩy sang JS qua `window.synaApply(...)` để chạy đúng
/// clip animation, chỉnh vật liệu phát sáng và cập nhật màn hình 7 đoạn —
/// xem [_bridgeJs].
///
/// - [interactive] = true (màn chi tiết): tự xoay chậm, kéo để xoay,
///   animation chạy lặp.
/// - [interactive] = false (thẻ lưới): mô hình đứng yên, animation đóng
///   băng ở một khung hình đẹp. Vì đứng yên nên sau khi render 3D xong,
///   khung hình được chụp lại (nền trong suốt) vào [ModelSnapshotCache] và
///   WebView được giải phóng — lần sau thẻ hiện ngay lập tức, cuộn mượt và
///   nhẹ RAM. Khi trạng thái đổi sang một trạng thái chưa có ảnh, WebView
///   được tạo lại để render + chụp trạng thái mới.
///
/// Trên nền tảng không có WebView (test / desktop) hiển thị
/// [fallbackImage] hoặc icon.
class DeviceModelView extends StatefulWidget {
  const DeviceModelView({
    required this.device,
    required this.spec,
    this.fallbackImage,
    this.fallbackIcon,
    this.interactive = true,
    super.key,
  });

  final Device device;
  final DeviceModelSpec spec;
  final String? fallbackImage;
  final IconData? fallbackIcon;
  final bool interactive;

  /// WebView 3D chỉ chạy trên Android / iOS / Web và không chạy trong test.
  static bool get isSupported {
    if (kIsWeb) return true;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  @override
  State<DeviceModelView> createState() => _DeviceModelViewState();
}

/// Giãn nhẹ thời điểm tạo WebView của các thẻ để không tạo cùng một frame.
int _cardSlot = 0;

class _DeviceModelViewState extends State<DeviceModelView> {
  WebViewController? _controller;
  Timer? _mountTimer;
  bool _mounted3d = false;
  bool _loaded = false;

  /// Payload dựng trang WebView lần đầu (relatedJs).
  String _webPayload = '{}';

  /// Trạng thái hiện tại (JSON) và khoá cache tương ứng.
  late String _state;
  late String _cacheKey;

  /// Ảnh chụp đang hiển thị (thẻ: ảnh chính; chi tiết: lớp che khi tải).
  Uint8List? _snapshot;

  /// Số lần chụp lại khi ảnh chụp ra trong suốt (model chưa vẽ xong).
  int _blankRetries = 0;
  static const _maxBlankRetries = 3;

  bool get _card => !widget.interactive;

  @override
  void initState() {
    super.initState();
    _state = _payload(widget.device);
    _cacheKey = ModelSnapshotCache.keyFor(widget.spec.src, _state);
    if (!DeviceModelView.isSupported) return;

    if (_card) {
      final hit = ModelSnapshotCache.memory(_cacheKey);
      if (hit != null) {
        _snapshot = hit;
        ModelSnapshotCache.rememberForDevice(widget.device.id, hit);
      } else {
        // Giữ ảnh gần nhất của thiết bị trên màn trong lúc tìm / render.
        _snapshot = ModelSnapshotCache.lastFor(widget.device.id);
        unawaited(_resolve());
      }
    } else {
      // Màn chi tiết: ảnh thẻ (nếu có) che trong lúc WebView khởi động.
      _snapshot = ModelSnapshotCache.lastFor(widget.device.id);
      // Khởi tạo sau frame đầu để không chặn animation chuyển màn.
      WidgetsBinding.instance.addPostFrameCallback((_) => _mount());
    }
  }

  @override
  void dispose() {
    _mountTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DeviceModelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _payload(widget.device);
    if (next == _state) return;
    _state = next;
    _cacheKey = ModelSnapshotCache.keyFor(widget.spec.src, _state);

    if (!_card) {
      _pushState();
      return;
    }
    final hit = ModelSnapshotCache.memory(_cacheKey);
    if (hit != null) {
      ModelSnapshotCache.rememberForDevice(widget.device.id, hit);
      setState(() {
        _snapshot = hit;
        _drop3d();
      });
      return;
    }
    unawaited(_resolve());
  }

  /// Thẻ: tìm ảnh trên đĩa; chưa có thì render bằng WebView.
  Future<void> _resolve() async {
    final key = _cacheKey;
    final bytes = await ModelSnapshotCache.load(key);
    if (!mounted || key != _cacheKey) return;
    if (bytes != null) {
      ModelSnapshotCache.rememberForDevice(widget.device.id, bytes);
      setState(() {
        _snapshot = bytes;
        _drop3d();
      });
      return;
    }
    if (_mounted3d) {
      _pushState();
    } else {
      final slot = _cardSlot++ % 6;
      _mountTimer?.cancel();
      _mountTimer = Timer(Duration(milliseconds: 30 * slot), _mount);
    }
  }

  void _mount() {
    if (!mounted) return;
    setState(() {
      _webPayload = _jsPayload();
      _loaded = false;
      _mounted3d = true;
    });
  }

  void _drop3d() {
    _mountTimer?.cancel();
    _mounted3d = false;
    _loaded = false;
    _controller = null;
  }

  void _pushState() {
    _controller?.runJavaScript(
      'window.synaApply && window.synaApply(${_jsPayload()});',
    );
  }

  /// Payload gửi JS: trạng thái + (thẻ) mã ảnh cần chụp.
  String _jsPayload() {
    final map = jsonDecode(_state) as Map<String, dynamic>;
    map['still'] = _card;
    if (_card) map['snap'] = _cacheKey;
    return jsonEncode(map);
  }

  void _onMessage(JavaScriptMessage message) {
    final text = message.message;
    if (!mounted) return;
    if (text == 'loaded') {
      setState(() => _loaded = true);
      return;
    }
    if (!text.startsWith('snap:')) return;
    try {
      final rest = text.substring(5);
      final sep = rest.indexOf(':');
      final id = rest.substring(0, sep);
      final dataUrl = rest.substring(sep + 1);
      final bytes = base64Decode(dataUrl.substring(dataUrl.indexOf(',') + 1));
      if (bytes.isEmpty) return;
      unawaited(_acceptSnapshot(id, bytes));
    } catch (e) {
      debugPrint('DeviceModelView snapshot: $e');
    }
  }

  /// Ảnh trong suốt → không lưu; chụp lại vài lần, vẫn trống thì giữ model 3D
  /// sống trên thẻ (như màn chi tiết) thay vì hiện ô trống.
  Future<void> _acceptSnapshot(String id, Uint8List bytes) async {
    if (await ModelSnapshotCache.isBlank(bytes)) {
      if (!mounted || id != _cacheKey) return;
      if (_blankRetries++ < _maxBlankRetries) {
        await Future<void>.delayed(Duration(milliseconds: 500 * _blankRetries));
        if (mounted && _mounted3d) _pushState();
      } else {
        setState(() => _snapshot = null);
      }
      return;
    }
    if (!mounted) return;
    _blankRetries = 0;
    try {
      ModelSnapshotCache.store(id, widget.device.id, bytes);
      if (id == _cacheKey) {
        // Đã có ảnh đúng trạng thái → giải phóng WebView.
        setState(() {
          _snapshot = bytes;
          _drop3d();
        });
      } else {
        // Trạng thái đã đổi trong lúc render → render tiếp trạng thái mới.
        _pushState();
      }
    } catch (e) {
      debugPrint('DeviceModelView snapshot: $e');
    }
  }

  /// Chỉ đưa vào các trường ảnh hưởng tới hình của từng loại model, để
  /// khoá cache không đổi vô ích (VD công suất của điều hoà).
  String _payload(Device d) {
    final kind = widget.spec.kind;
    final state = (d.gateState ?? '').toUpperCase();
    final level = ((d.brightness ?? (d.isOn ? 100 : 0)) / 100).clamp(0.0, 1.0);
    final color = d.rgbColor;
    final alert =
        d.safetyTripped == true ||
        const {
          'ALARM',
          'ALERT',
          'DETECTED',
          'MOTION',
          'FIRE',
          'GAS',
          'TRIGGERED',
          'FALL',
        }.contains(state);

    return jsonEncode({
      'kind': kind.name,
      // TV / điều hoà không biết trạng thái thật → luôn vẽ đang bật.
      'on': d.isOn || d.hasUnknownPowerState,
      if (kind == DeviceModelKind.lamp || kind == DeviceModelKind.rgb)
        'level': (level * 100).round() / 100,
      if (kind == DeviceModelKind.rgb && color != null)
        'color': [
          for (final c in [color.r, color.g, color.b]) (c * 100).round() / 100,
        ],
      if (kind == DeviceModelKind.shutter)
        'gate': d.gateState ?? (d.isOn ? 'CLOSED' : 'OPEN'),
      if (kind == DeviceModelKind.ac) 'swing': d.acSwing ?? false,
      if (kind == DeviceModelKind.ac || kind == DeviceModelKind.fan)
        'speed': switch ((d.acFan ?? '').toUpperCase()) {
          'LOW' || '1' => 0.6,
          'HIGH' || '3' => 1.6,
          _ => 1.0,
        },
      if (widget.spec.isSensor) 'alert': alert,
      if (kind == DeviceModelKind.sensorDoor)
        'open': state == 'OPEN' || state == 'OPENED',
      if (kind == DeviceModelKind.sensorTh) ...{
        'temp': d.temperature,
        'hum': d.humidity,
      },
      if (kind == DeviceModelKind.sensorEnergy) 'watts': d.energyWatts?.round(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final icon = _Fallback(
      image: widget.fallbackImage,
      icon: widget.fallbackIcon ?? DeviceVisuals.iconFor(widget.device),
    );

    if (!DeviceModelView.isSupported) return icon;

    final snapshot = _snapshot;
    final cover = snapshot != null
        ? Image.memory(
            snapshot,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          )
        : icon;

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Ảnh chụp / icon — ẩn khi WebView đã vẽ xong để không chồng hình.
          IgnorePointer(
            child: AnimatedOpacity(
              duration: GlassTokens.durationSlow,
              // Web không có JavascriptChannel → bỏ lớp che khi đã có 3D.
              opacity: _mounted3d && (_loaded || kIsWeb) ? 0 : 1,
              child: cover,
            ),
          ),
          if (_mounted3d) _buildViewer(),
        ],
      ),
    );
  }

  Widget _buildViewer() {
    final spec = widget.spec;
    final interactive = widget.interactive;

    final viewer = ModelViewer(
      key: ValueKey('${spec.src}#$_webPayload'),
      src: spec.src,
      alt: widget.device.name,
      backgroundColor: Colors.transparent,
      cameraControls: interactive,
      // Tự xoay chậm như mô hình ngôi nhà ở Home; dừng khi người dùng kéo
      // và tự xoay lại sau 1.5 s.
      autoRotate: interactive,
      autoRotateDelay: 1500,
      rotationPerSecond: '22deg',
      disablePan: true,
      disableZoom: true,
      disableTap: !interactive,
      touchAction: TouchAction.panY,
      interactionPrompt: InteractionPrompt.none,
      cameraOrbit: spec.cameraOrbit,
      cameraTarget: spec.cameraTarget,
      fieldOfView: spec.fieldOfView,
      minCameraOrbit: 'auto 25deg auto',
      maxCameraOrbit: 'auto 150deg auto',
      interpolationDecay: 120,
      environmentImage: 'neutral',
      exposure: 1.05,
      shadowIntensity: interactive ? 0.9 : 0.6,
      shadowSoftness: 1,
      debugLogging: false,
      relatedJs: _bridgeJs.replaceFirst('%INITIAL%', _webPayload),
      javascriptChannels: {
        JavascriptChannel('SynaBridge', onMessageReceived: _onMessage),
      },
      onWebViewCreated: (controller) => _controller = controller,
    );

    // Thẻ lưới: WebView không nhận chạm → tap / cuộn thuộc về thẻ.
    return interactive ? viewer : IgnorePointer(child: viewer);
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.image, required this.icon});

  final String? image;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconWidget = Center(
      child: Icon(
        icon,
        size: 72,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
      ),
    );
    if (image == null) return iconWidget;
    return Image.asset(
      image!,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => iconWidget,
    );
  }
}

/// Cầu nối JS chạy trong trang model-viewer.
///
/// model-viewer chỉ phát MỘT clip tại một thời điểm, nên với mỗi trạng
/// thái ta chọn clip biểu cảm nhất (VD quạt bật → `Fan_Spin` lặp) hoặc tua
/// tới cuối clip một lần (khoá / TV / cổng) khi mới mở màn. Ở chế độ
/// `still` (thẻ lưới) mọi clip lặp được dừng ở giữa clip, và nếu payload
/// có `snap` thì sau khi áp trạng thái sẽ chụp khung hình (nền trong suốt)
/// gửi về Flutter qua `SynaBridge` (`snap:<id>:<dataURL>`).
///
/// Màn hình 7 đoạn của cảm biến (nhiệt độ, công suất) cần gán vật liệu
/// theo node — API công khai của model-viewer không có, nên dùng scene
/// three.js nội bộ (`Symbol('scene')`); lỗi thì bỏ qua, model vẫn hiển thị.
const _bridgeJs = r'''
(function () {
  var mv = document.querySelector('model-viewer');
  var orig = {};
  var loaded = false, first = true, last = null;
  var pending = %INITIAL%;
  var LAMP = ['L1_Bulb_Emissive', 'L1_Diffuser_Emissive', 'L2_Glass_Emissive',
    'L3_Lens_Emissive', 'L4_Lens_Emissive', 'Lamp_Bulb_Emissive',
    'Lamp_Shade_Emissive'];
  var GREEN = [0.1, 1, 0.35], RED = [1, 0.08, 0.03];
  var SEG = {0:'abcdef',1:'bc',2:'abged',3:'abgcd',4:'fgbc',5:'afgcd',
    6:'afgedc',7:'abc',8:'abcdefg',9:'abcdfg'};

  function mat(n) {
    try { return mv.model ? mv.model.getMaterialByName(n) : null; }
    catch (e) { return null; }
  }
  function emis(n, k, color) {
    var m = mat(n); if (!m) return;
    if (!orig[n]) {
      orig[n] = { f: Array.prototype.slice.call(m.emissiveFactor, 0, 3),
                  s: (m.emissiveStrength || 1) };
    }
    var o = orig[n];
    if (k <= 0) { m.setEmissiveFactor([0, 0, 0]); return; }
    m.setEmissiveFactor(color || o.f);
    if (m.setEmissiveStrength) m.setEmissiveStrength(Math.max(0.01, o.s * k));
  }

  // ── three.js scene (màn hình 7 đoạn) ─────────────────────────────
  function scene3() {
    try {
      var sym = Object.getOwnPropertySymbols(mv)
        .find(function (x) { return x.description === 'scene'; });
      return sym ? mv[sym] : null;
    } catch (e) { return null; }
  }
  function threeMat(sc, name) {
    var found = null;
    sc.traverse(function (o) {
      if (found || !o.isMesh) return;
      var ms = Array.isArray(o.material) ? o.material : [o.material];
      ms.forEach(function (m) { if (m && m.name === name) found = m; });
    });
    return found;
  }
  // text: chuỗi chữ số, ' ' = tắt hết đoạn.
  function digits(prefix, text, onName, offName) {
    try {
      var sc = scene3(); if (!sc) return;
      var on = threeMat(sc, onName), off = threeMat(sc, offName);
      if (!on || !off) return;
      text.split('').forEach(function (ch, i) {
        'abcdefg'.split('').forEach(function (s) {
          var lit = ch !== ' ' && SEG[+ch] && SEG[+ch].indexOf(s) >= 0;
          var n = sc.getObjectByName(prefix + i + '_' + s);
          if (n) n.traverse(function (o) { if (o.isMesh) o.material = lit ? on : off; });
        });
      });
      if (sc.queueRender) sc.queueRender();
    } catch (e) {}
  }
  function pad(v, n) {
    var s = String(v); while (s.length < n) s = ' ' + s;
    return s.slice(-n);
  }

  // ── Animation ────────────────────────────────────────────────────
  var still = false;
  async function useClip(n) {
    if (mv.animationName !== n) { mv.animationName = n; await mv.updateComplete; }
  }
  async function seek(n, t) {
    await useClip(n); mv.play(); mv.pause();
    mv.currentTime = t * (mv.duration || 0);
  }
  async function once(n) {
    if (still) return seek(n, 1);
    await useClip(n); mv.timeScale = 1; mv.currentTime = 0;
    mv.play({ repetitions: 1 });
  }
  async function loop(n, speed) {
    if (still) return seek(n, 0.45);
    await useClip(n); mv.timeScale = speed || 1;
    if (mv.paused) mv.play();
  }
  async function rest(n) { await seek(n, 0); }
  function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
  function frames() {
    return new Promise(function (r) {
      requestAnimationFrame(function () { requestAnimationFrame(r); });
    });
  }
  async function snap(id) {
    await frames(); await wait(250); await frames();
    try {
      var blob = await mv.toBlob({ mimeType: 'image/webp',
        qualityArgument: 0.92, idealAspect: false });
      var url = await new Promise(function (res, rej) {
        var fr = new FileReader();
        fr.onload = function () { res(fr.result); };
        fr.onerror = rej;
        fr.readAsDataURL(blob);
      });
      SynaBridge.postMessage('snap:' + id + ':' + url);
    } catch (e) {}
  }
  async function toggleClip(init, changed, onClip, offClip, on) {
    var clip = on ? onClip : offClip;
    if (init) await seek(clip, 1); else if (changed) await once(clip);
  }
  // Chờ clip phát 1 lần chạy xong (sự kiện 'finished'), có hạn chờ phòng khi
  // không có sự kiện.
  function finished() {
    var ms = (mv.duration || 1.1) * 1000 + 400;
    return new Promise(function (r) {
      var done = false;
      function f() {
        if (done) return; done = true;
        mv.removeEventListener('finished', f); r();
      }
      mv.addEventListener('finished', f);
      setTimeout(f, ms);
    });
  }

  // ── Máy tính: Power_On → PC_Run (lặp) / Power_Off ─────────────────
  var PC = ['Computer_Screen_Emissive', 'Computer_Fan_Emissive',
    'Computer_Case_Emissive', 'Computer_Keyboard_Emissive',
    'Computer_Monitor_LED_Emissive'];
  var PC_LED = 'Computer_Power_LED_Emissive';
  var pcSeq = 0;
  function pcLights(k) { PC.forEach(function (n) { emis(n, k); }); }
  async function computer(init, changed, on) {
    var seq = ++pcSeq;
    // Mở màn / thẻ lưới / không đổi trạng thái: hiện ngay trạng thái cuối.
    if (still || init || !changed) {
      emis(PC_LED, on ? 1 : 0); pcLights(on ? 1 : 0);
      if (on) await loop('PC_Run', 1); else await seek('Power_Off', 1);
      return;
    }
    if (on) {
      emis(PC_LED, 1);            // đèn nguồn sáng trước
      await once('Power_On');     // nút nguồn lún, màn hình bung ra, quạt quay
      await wait(250); if (seq !== pcSeq) return;
      pcLights(1);                // LED RGB, bàn phím, màn hình sáng lên
      await finished(); if (seq !== pcSeq) return;
      await loop('PC_Run', 1);    // quạt quay đều
    } else {
      await once('Power_Off');    // màn hình thu lại, quạt chậm dần
      await wait(200); if (seq !== pcSeq) return;
      emis('Computer_Screen_Emissive', 0);
      await finished(); if (seq !== pcSeq) return;
      pcLights(0); emis(PC_LED, 0);
    }
  }

  async function apply(s) {
    if (!loaded) { pending = s; return; }
    still = !!s.still;
    var prev = last || {}; last = s;
    var init = first; first = false;
    var on = !!s.on, changed = prev.on !== on;
    var alert = !!s.alert;
    var k = on ? Math.max(0.06, Math.pow(s.level == null ? 1 : s.level, 1.4)) : 0;
    switch (s.kind) {
      case 'lamp':
        LAMP.forEach(function (n) { emis(n, k); });
        break;
      case 'rgb':
        ['RGB_Ring_Emissive', 'RGB_Globe_Emissive', 'RGB_Core_Emissive']
          .forEach(function (n) { emis(n, k, s.color); });
        await toggleClip(init, changed, 'Power_On', 'Power_Off', on);
        break;
      case 'ac':
        emis('AC_Display_Emissive', on ? 1 : 0);
        emis('AC_Air_Emissive', on ? 1 : 0);
        // Tư thế mặc định của cánh trong GLB là mở → Airflow vẫn thấy cánh mở.
        if (on) await loop(s.swing ? 'Louver_Swing' : 'Airflow', s.speed);
        else await seek('Louver_Close', 1);
        break;
      case 'fan':
        emis('Fan_LED_Emissive', on ? 1 : 0);
        emis('Fan_Wind_Emissive', on ? 1 : 0);
        if (on) await loop('Fan_Spin', s.speed); else mv.pause();
        break;
      case 'lock':
        emis('Lock_Keypad_Emissive', on ? 0 : 1);
        emis('Lock_LED_Green_Emissive', on ? 0 : 1);
        emis('Lock_LED_Red_Emissive', on ? 1 : 0);
        await toggleClip(init, changed, 'Lock', 'Unlock', on);
        break;
      case 'curtain':
        await toggleClip(init, changed, 'Curtain_Open', 'Curtain_Close', on);
        break;
      case 'pump':
        emis('Pump_Status_Emissive', on ? 1 : 0);
        emis('Pump_Water_Emissive', on ? 1 : 0);
        if (on) await loop('Pump_Run', 1);
        else if (init) await seek('Pump_Stop', 1);
        else if (changed) await once('Pump_Stop');
        break;
      case 'tv':
        emis('TV_Standby_LED_Emissive', on ? 0 : 1);
        emis('TV_Screen_Emissive', on ? 1 : 0);
        await toggleClip(init, changed, 'TV_PowerOn', 'TV_PowerOff', on);
        break;
      case 'computer':
        await computer(init, changed, on);
        break;
      case 'plug':
        ['Plug_Icon_Emissive', 'Plug_Ring_Emissive', 'Plug_LED_Emissive']
          .forEach(function (n) { emis(n, on ? 1 : 0); });
        await toggleClip(init, changed, 'Power_On', 'Power_Off', on);
        break;
      case 'shutter':
        var g = s.gate, pg = prev.gate;
        emis('Shutter_Status_LED_Emissive',
             (g === 'OPENING' || g === 'CLOSING') ? 1 : 0.15);
        if (g === 'OPENING') await once('Shutter_Open');
        else if (g === 'CLOSING') await once('Shutter_Close');
        else if (g === 'STOPPED') mv.pause();
        else if (g === 'OPEN') {
          if (init) await seek('Shutter_Open', 1);
          else if (pg !== 'OPEN' && pg !== 'OPENING') await once('Shutter_Open');
        } else {
          if (init) await seek('Shutter_Close', 1);
          else if (pg !== 'CLOSED' && pg !== 'CLOSING') await once('Shutter_Close');
        }
        break;

      // ── Cảm biến ──────────────────────────────────────────────────
      case 'sensorTh':
        var t = s.temp, h = s.hum;
        digits('TH_Temp_', t == null ? '   '
          : pad(Math.round(Math.abs(t) * 10), 3).replace(/^0/, ' '),
          'Sensor_EInk_Ink', 'Sensor_EInk_Off');
        digits('TH_Hum_', h == null ? '  ' : pad(Math.min(99, Math.round(h)), 2),
          'Sensor_EInk_Ink', 'Sensor_EInk_Off');
        if (!init && !still && (prev.temp !== t || prev.hum !== h)) {
          await once('EInk_Refresh');
        }
        break;
      case 'sensorMotion':
        if (alert) await loop('Motion_Detected', 1); else await rest('Motion_Detected');
        break;
      case 'sensorGas':
        emis('Gas_Status_Emissive', 1, alert ? RED : GREEN);
        if (alert) await loop('Gas_Alarm', 1); else await rest('Gas_Alarm');
        break;
      case 'sensorDoor':
        var open = !!s.open;
        if (init) await seek(open ? 'Door_Open' : 'Door_Close', 1);
        else if (prev.open !== open) await once(open ? 'Door_Open' : 'Door_Close');
        break;
      case 'sensorRadar':
        emis('Radar_Status_Emissive', 1,
             alert ? RED : (on ? [0.1, 0.9, 0.85] : [0.04, 0.16, 0.15]));
        if (alert) await loop('Fall_Alert', 1);
        else if (on) await loop('Radar_Scan', 1);
        else await rest('Radar_Scan');
        break;
      case 'sensorEnergy':
        var w = s.watts == null ? 0 : Math.max(0, Math.round(s.watts));
        digits('Energy_Dig_', pad(Math.min(9999, w), 4),
               'Energy_LCD_Seg_On', 'Energy_LCD_Seg_Off');
        if (w > 0) await loop('Power_Flow', Math.min(3, Math.max(0.15, w / 1000)));
        else await rest('Power_Flow');
        break;
      case 'sensorLight':
        if (on) await loop('Light_Incoming', 1); else await rest('Light_Incoming');
        break;
      case 'sensorFlame':
        emis('Flame_Status_Emissive', 1, alert ? RED : GREEN);
        if (alert) await loop('Fire_Alarm', 1); else await rest('Fire_Alarm');
        break;
    }
    if (s.snap) await snap(s.snap);
  }

  mv.addEventListener('load', function () {
    loaded = true;
    var s = pending; pending = null;
    Promise.resolve(s ? apply(s) : null).catch(function () {}).then(function () {
      try { SynaBridge.postMessage('loaded'); } catch (e) {}
    });
  });
  window.synaApply = function (s) { apply(s).catch(function () {}); };
})();
''';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/shell.dart';

/// 包住整个界面（含弹窗），截图就截它。
final shotBoundary = GlobalKey(debugLabel: 'shotBoundary');

/// 开发预览版专用：让 AI 看到真实画面。正式版（release）不启动。
///
/// 只听本机 127.0.0.1，默认 8770（被占就换，实际地址写在 .shots/port.txt），外面的机器连不上：
/// - GET /pages             导航页列表和当前页
/// - GET /keys              当前画面上能点的东西（带 Key 的控件）
/// - GET /go?page=订单       切到某一页
/// - GET /tap?key=nav.订单   点一下某个带 Key 的控件（按钮、卡片）
/// - GET /back              关掉最上面的弹窗
/// - GET /shot?page=订单&name=xx&scale=1   （可选先切页）截图，返回 PNG，同时存到 .shots/xx.png
class ShotApi {
  ShotApi(this.container, {this.wait});
  final ProviderContainer container;

  /// 测试里换成 pumpAndSettle；真程序里等 700ms。
  final Future<void> Function()? wait;

  Map<String, Object> pages() => {
    'pages': [for (final n in navItems) n.label],
    'current': navItems[container.read(navIndexProvider)].label,
  };

  Future<bool> go(String page) async {
    final i = navItems.indexWhere((n) => n.label == page);
    if (i < 0) return false;
    container.read(navIndexProvider.notifier).go(i);
    await settle();
    return true;
  }

  /// 画面上所有带字符串 Key 的控件。
  List<String> keys() {
    final out = <String>{};
    void visit(Element e) {
      final k = e.widget.key;
      if (k is ValueKey<String>) out.add(k.value);
      e.visitChildren(visit);
    }

    shotBoundary.currentContext?.visitChildElements(visit);
    return out.toList()..sort();
  }

  /// 找到这个 Key 的控件，调它（或它里面第一个可点的东西）的点击。
  Future<bool> tap(String key) async {
    Element? target;
    void find(Element e) {
      if (target != null) return;
      final k = e.widget.key;
      if (k is ValueKey<String> && k.value == key) {
        target = e;
        return;
      }
      e.visitChildren(find);
    }

    shotBoundary.currentContext?.visitChildElements(find);
    if (target == null) return false;
    VoidCallback? cb;
    void findTap(Element e) {
      if (cb != null) return;
      final w = e.widget;
      if (w is FButton && w.onPress != null) {
        cb = w.onPress;
      } else if (w is FTappable && w.onPress != null) {
        cb = w.onPress;
      } else if (w is InkWell && w.onTap != null) {
        cb = w.onTap;
      } else if (w is ButtonStyleButton && w.onPressed != null) {
        cb = w.onPressed;
      } else if (w is IconButton && w.onPressed != null) {
        cb = w.onPressed;
      } else if (w is GestureDetector && w.onTap != null) {
        cb = w.onTap;
      } else if (w is ChoiceChip && w.onSelected != null) {
        final f = w.onSelected!;
        cb = () => f(!w.selected);
      } else if (w is Checkbox && w.onChanged != null) {
        final f = w.onChanged!;
        cb = () => f(!(w.value ?? false));
      } else if (w is FSwitch && w.onChange != null) {
        final f = w.onChange!;
        cb = () => f(!w.value);
      } else if (w is Switch && w.onChanged != null) {
        final f = w.onChanged!;
        cb = () => f(!w.value);
      }
      if (cb == null) e.visitChildren(findTap);
    }

    findTap(target!);
    if (cb == null) return false;
    cb!();
    await settle();
    return true;
  }

  Future<bool> back() async {
    final ctx = shotBoundary.currentContext;
    if (ctx == null) return false;
    NavigatorState? nav;
    void find(Element e) {
      if (nav != null) return;
      if (e is StatefulElement && e.state is NavigatorState) {
        nav = e.state as NavigatorState;
        return;
      }
      e.visitChildren(find);
    }

    ctx.visitChildElements(find);
    final popped = await nav?.maybePop() ?? false;
    await settle();
    return popped;
  }

  /// 等动画、网络请求大致走完。
  Future<void> settle([Duration d = const Duration(milliseconds: 700)]) async {
    if (wait != null) return wait!();
    await Future<void>.delayed(d);
    await SchedulerBinding.instance.endOfFrame;
  }

  Future<Uint8List> capture({double scale = 1}) async {
    if (SchedulerBinding.instance.hasScheduledFrame) await SchedulerBinding.instance.endOfFrame;
    final ro = shotBoundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image img = await ro.toImage(pixelRatio: scale);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }
}

/// 开 HTTP 服务。只在 debug 的桌面版里调。
Future<HttpServer?> startShotServer(ProviderContainer container, {int port = 8770, String dir = '.shots'}) async {
  final api = ShotApi(container);
  // Windows 常把一段端口保留给 WSL/Hyper-V（报 errno 10013），绑不上就换下一个，最后让系统随便给一个
  HttpServer? server;
  for (final p in [
    port,
    if (port != 0) ...[18770, 28770, 38770, 0],
  ]) {
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, p);
      break;
    } catch (e) {
      debugPrint('截图接口端口 $p 用不了：$e');
    }
  }
  if (server == null) return null;
  final url = 'http://127.0.0.1:${server.port}';
  try {
    final f = File('$dir/port.txt');
    await f.parent.create(recursive: true);
    await f.writeAsString(url);
  } catch (_) {}
  debugPrint('截图接口：$url/pages （地址也写在 $dir/port.txt）');
  server.listen((req) async {
    final q = req.uri.queryParameters;
    final res = req.response;
    Future<void> json(Object body, [int status = 200]) async {
      res.statusCode = status;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(body));
      await res.close();
    }

    try {
      switch (req.uri.path) {
        case '/pages':
          await json(api.pages());
        case '/keys':
          await json(api.keys());
        case '/go':
          final ok = await api.go(q['page'] ?? '');
          await json({'ok': ok, ...api.pages()}, ok ? 200 : 404);
        case '/tap':
          final ok = await api.tap(q['key'] ?? '');
          await json({'ok': ok}, ok ? 200 : 404);
        case '/back':
          await json({'ok': await api.back()});
        case '/shot':
          final page = q['page'];
          if (page != null && !await api.go(page)) {
            await json({'ok': false, 'error': '没有这一页：$page'}, 404);
            return;
          }
          final png = await api.capture(scale: double.tryParse(q['scale'] ?? '') ?? 1);
          final name = (q['name'] ?? page ?? 'latest').replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
          final f = File('$dir/$name.png');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(png);
          res.headers.contentType = ContentType('image', 'png');
          res.add(png);
          await res.close();
        default:
          await json({
            'error': '不认识',
            'paths': ['/pages', '/keys', '/go?page=', '/tap?key=', '/back', '/shot?page=&name=&scale='],
          }, 404);
      }
    } catch (e) {
      await json({'ok': false, 'error': '$e'}, 500);
    }
  });
  return server;
}

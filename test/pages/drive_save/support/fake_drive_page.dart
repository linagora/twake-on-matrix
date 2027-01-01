import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class FakeDrivePages extends InAppWebViewPlatform {
  final opened = <FakeDrivePage>[];

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _FakeWebViewWidget(params, opened.add);
}

class FakeDrivePage extends PlatformInAppWebViewController {
  FakeDrivePage(this._params)
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 'fake'),
      );

  final PlatformInAppWebViewWidgetCreationParams _params;
  final scripts = <String>[];
  late JavaScriptHandlerCallback _onMessage;
  bool closed = false;

  WebUri? get _url => _params.initialUrlRequest?.url;

  String get _token => RegExp(
    r'^\s+"([A-Za-z0-9+/=]+)"$',
    multiLine: true,
  ).firstMatch(_params.initialUserScripts!.single.source)![1]!;

  void say(String event, [Map<String, Object> extra = const {}]) {
    final type = 'intent-${_url!.pathSegments.last}:$event';
    unawaited(
      Future.sync(
        () => _onMessage([
          jsonEncode({'type': type, ...extra}),
          _token,
        ]),
      ),
    );
  }

  void open() => _params.onWebViewCreated?.call(
    _params.controllerFromPlatform?.call(this) ?? this,
  );

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) => _onMessage = callback;

  @override
  Future<WebUri?> getUrl() async => _url;

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    scripts.add(source);
    return 'ok';
  }

  @override
  void dispose({bool isKeepAlive = false}) {}
}

class _FakeWebViewWidget extends PlatformInAppWebViewWidget {
  _FakeWebViewWidget(super.params, this._onOpened) : super.implementation();

  final ValueChanged<FakeDrivePage> _onOpened;

  @override
  Widget build(BuildContext context) =>
      _FakeWebViewBody(FakeDrivePage(params), _onOpened);

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;

  @override
  void dispose() {}
}

class _FakeWebViewBody extends StatefulWidget {
  const _FakeWebViewBody(this.page, this.onOpened);

  final FakeDrivePage page;
  final ValueChanged<FakeDrivePage> onOpened;

  @override
  State<_FakeWebViewBody> createState() => _FakeWebViewBodyState();
}

class _FakeWebViewBodyState extends State<_FakeWebViewBody> {
  late final FakeDrivePage _page = widget.page;

  @override
  void initState() {
    super.initState();
    widget.onOpened(_page);
    _page.open();
  }

  @override
  void dispose() {
    _page.closed = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

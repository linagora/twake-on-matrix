import 'package:twake_chat/utils/secure_storage.dart';
import 'package:flutter/material.dart';

import 'package:flutter_app_lock/flutter_app_lock.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:pin_code_text_field/pin_code_text_field.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/config/themes.dart';

import 'layouts/login_scaffold.dart';
import 'theme_builder.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  LockScreenState createState() => LockScreenState();
}

class LockScreenState extends State<LockScreen> {
  final TextEditingController _textEditingController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _wrongInput = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // The app above decides whether Back stays in Flutter.
      onNavigationNotification: (_) => false,
      themeMode: ThemeController.watchMode(context),
      theme: TwakeThemes.buildTheme(context, Brightness.light),
      darkTheme: TwakeThemes.buildTheme(context, Brightness.dark),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Builder(
        builder: (context) => LoginScaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            elevation: 0,
            centerTitle: true,
            title: Text(L10n.of(context)!.pleaseEnterYourPin),
            backgroundColor: Colors.transparent,
          ),
          body: Container(
            decoration: BoxDecoration(
              color: TwakeThemes.backgroundColor(context),
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                stops: const [0.1, 0.4, 0.6, 0.9],
                colors: [
                  Theme.of(context).secondaryHeaderColor.withAlpha(16),
                  Theme.of(context).primaryColor.withAlpha(16),
                  Theme.of(context).colorScheme.secondary.withAlpha(16),
                  TwakeThemes.backgroundColor(context).withAlpha(16),
                ],
              ),
            ),
            alignment: Alignment.center,
            child: PinCodeTextField(
              autofocus: true,
              controller: _textEditingController,
              focusNode: _focusNode,
              pinBoxRadius: AppConfig.borderRadius,
              pinBoxColor: Theme.of(context).colorScheme.surfaceContainer,
              defaultBorderColor: Theme.of(context).colorScheme.outline,
              hasTextBorderColor: Theme.of(context).colorScheme.outline,
              highlight: true,
              highlightColor: Theme.of(context).colorScheme.primary,
              errorBorderColor: Theme.of(context).colorScheme.error,
              pinTextStyle: TextStyle(
                fontSize: 32,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              hideCharacter: true,
              hasError: _wrongInput,
              onDone: (String input) async {
                if (input ==
                    await ([
                          TargetPlatform.linux,
                        ].contains(Theme.of(context).platform)
                        ? SharedPreferences.getInstance().then(
                            (prefs) => prefs.getString(SettingKeys.appLockKey),
                          )
                        : secureStorage.read(key: SettingKeys.appLockKey))) {
                  AppLock.of(context)!.didUnlock();
                } else {
                  _textEditingController.clear();
                  setState(() => _wrongInput = true);
                  _focusNode.requestFocus();
                }
              },
            ),
          ),
        ),
      ),
    );
  }
}

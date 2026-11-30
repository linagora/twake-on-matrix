import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/settings_flag_controller.dart';

class SettingsSwitchListTile extends ConsumerWidget {
  final bool defaultValue;
  final String storeKey;
  final String title;
  final Function(bool)? onChanged;

  const SettingsSwitchListTile.adaptive({
    super.key,
    this.defaultValue = false,
    required this.storeKey,
    required this.title,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flag = settingsFlagControllerProvider(storeKey, defaultValue);
    return SwitchListTile.adaptive(
      value: ref.watch(flag).value ?? defaultValue,
      title: Text(title),
      onChanged: (bool newValue) {
        final kept = ref.read(flag.notifier).set(newValue);
        unawaited(kept.then((value) => onChanged?.call(value)));
      },
    );
  }
}

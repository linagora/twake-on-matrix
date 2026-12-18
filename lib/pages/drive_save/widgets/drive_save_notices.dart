import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/drive_save/drive_save_toast_text.dart';
import 'package:twake_chat/pages/drive_save/providers/drive_save_batch.provider.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

class DriveSaveNotices extends ConsumerStatefulWidget {
  const DriveSaveNotices({super.key, required this.child});

  static const savedToastDuration = Duration(seconds: 8);

  final Widget child;

  @override
  ConsumerState<DriveSaveNotices> createState() => _DriveSaveNoticesState();
}

class _DriveSaveNoticesState extends ConsumerState<DriveSaveNotices> {
  static const _text = DriveSaveToastText();

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _toast;

  @override
  Widget build(BuildContext context) {
    ref.listen(driveSaveBatchProvider, (_, batch) {
      if (batch != null) _showBatch(batch);
    });
    ref.listen(activeUserIdProvider, (_, _) => _dismissToast());
    return widget.child;
  }

  void _showBatch(DriveSaveBatch batch) {
    final allSaved = batch.failed.isEmpty && batch.unconfirmed.isEmpty;
    _toast = TwakeSnackBar.show(
      context,
      _text.ofBatch(L10n.of(context)!, batch),
      kind: allSaved ? TwakeToastKind.success : TwakeToastKind.error,
      duration: batch.saved.isEmpty
          ? null
          : DriveSaveNotices.savedToastDuration,
    );
  }

  void _dismissToast() {
    final toast = _toast;
    _toast = null;
    if (toast == null) return;
    TwakeSnackBar.dismiss(ScaffoldMessenger.of(context), toast);
  }
}

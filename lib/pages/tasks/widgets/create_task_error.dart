import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class CreateTaskError extends StatelessWidget {
  const CreateTaskError(this.message, {super.key, this.textAlign});

  final String message;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      textAlign: textAlign,
      style: LinagoraTextStyle.material().bodyMedium4.copyWith(
        color: Theme.of(context).colorScheme.error,
      ),
    ),
  );
}

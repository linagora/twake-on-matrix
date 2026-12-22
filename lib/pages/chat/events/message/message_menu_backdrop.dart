import 'dart:ui';

import 'package:flutter/material.dart';

class MessageMenuBackdrop extends StatelessWidget {
  const MessageMenuBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
        child: Container(color: const Color(0xFF636363).withOpacity(0.2)),
      ),
    );
  }
}

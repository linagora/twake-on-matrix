import 'package:flutter/material.dart';

class CallControl extends StatelessWidget {
  const CallControl({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.color,
    this.isSelected,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color? color;
  final bool? isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const onDark = Colors.white;
    return IconButton.filled(
      tooltip: label,
      isSelected: isSelected,
      onPressed: onPressed,
      iconSize: 28,
      style: IconButton.styleFrom(
        backgroundColor: color ?? const Color(0xFF484649),
        foregroundColor: onDark,
        padding: const EdgeInsets.all(16),
      ),
      icon: Icon(icon),
    );
  }
}

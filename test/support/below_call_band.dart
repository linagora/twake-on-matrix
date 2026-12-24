import 'package:flutter/widgets.dart';

Widget belowCallBand(double bandHeight, BuildContext context, Widget? child) {
  return Column(
    children: [
      SizedBox(height: bandHeight),
      Expanded(
        child: MediaQuery(
          data: MediaQuery.of(context).removePadding(removeTop: true),
          child: child!,
        ),
      ),
    ],
  );
}

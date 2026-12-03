import 'package:flutter/material.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

class CenterLoadingIndicator extends StatelessWidget {
  /// Medium for pagination, large for the body of a page.
  final TwakeProgressIndicatorSize size;

  const CenterLoadingIndicator({
    super.key,
    this.size = TwakeProgressIndicatorSize.medium,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(child: TwakeProgressIndicator(size: size)),
    );
  }
}

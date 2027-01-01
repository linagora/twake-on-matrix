import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/gif_picker/gif_picker_controller.dart';
import 'package:twake_chat/pages/gif_picker/states/gif_picker_state.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';
import 'package:twake_chat/widgets/context_menu_builder_ios_paste_without_permission.dart';
import 'package:twake_chat/widgets/search/empty_search_widget.dart';
import 'package:twake_chat/widgets/twake_components/twake_search_bar.dart';

class GifPickerSheet extends ConsumerWidget {
  const GifPickerSheet({super.key, required this.searchPlaceholder});

  final String searchPlaceholder;

  static const _spacing = 8.0;
  static const _loadMoreExtent = 400.0;
  static const _tileRadius = 12.0;

  static Future<Gif?> show(
    BuildContext context, {
    required String searchPlaceholder,
  }) => showAdaptiveBottomSheet<Gif>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => GifPickerSheet(searchPlaceholder: searchPlaceholder),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = gifPickerControllerProvider(
      Localizations.localeOf(context).languageCode,
    );
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    return Padding(
      padding: EdgeInsets.only(
        left: _spacing * 2,
        right: _spacing * 2,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          TwakeSearchBar(
            key: const ValueKey('gif_search_field'),
            hintText: searchPlaceholder,
            clearTooltip: L10n.of(context)!.clear,
            contextMenuBuilder: mobileTwakeContextMenuBuilder,
            onChanged: controller.onQueryChanged,
          ),
          const SizedBox(height: _spacing),
          SizedBox(
            height: 2,
            child: state.isLoading ? const LinearProgressIndicator() : null,
          ),
          Expanded(child: _body(context, state, controller)),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    GifPickerState state,
    GifPickerController controller,
  ) {
    final failed = !state.isLoading && state.hasFailed;
    if (state.gifs.isEmpty && failed) {
      return _GifFailure(onRetry: controller.retry);
    }
    if (state.gifs.isEmpty && !state.isLoading) {
      return const Align(
        alignment: Alignment.topCenter,
        child: EmptySearchWidget(),
      );
    }
    return Column(
      children: [
        Expanded(child: _grid(state, controller)),
        if (failed) _GifFailure(onRetry: controller.retry),
      ],
    );
  }

  Widget _grid(GifPickerState state, GifPickerController controller) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < _loadMoreExtent) {
          controller.loadMore();
        }
        return false;
      },
      child: GridView.builder(
        padding: const EdgeInsets.symmetric(vertical: _spacing),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: _spacing,
          crossAxisSpacing: _spacing,
          childAspectRatio: 4 / 3,
        ),
        itemCount: state.gifs.length,
        itemBuilder: (context, index) => _GifTile(gif: state.gifs[index]),
      ),
    );
  }
}

class _GifFailure extends StatelessWidget {
  const _GifFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(GifPickerSheet._spacing),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.gifSearchUnavailable,
            key: const ValueKey('gif_message'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          LinagoraButton(
            key: const ValueKey('gif_retry'),
            variant: LinagoraButtonVariant.text,
            label: l10n.gifSearchRetry,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _GifTile extends StatelessWidget {
  const _GifTile({required this.gif});

  final Gif gif;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = gif.title.isEmpty ? L10n.of(context)!.gifUntitled : gif.title;
    return Semantics(
      button: true,
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(GifPickerSheet._tileRadius),
        child: Material(
          color: colors.surfaceContainerHighest,
          child: InkWell(
            key: ValueKey('gif_tile_${gif.id}'),
            onTap: () => Navigator.of(context).pop(gif),
            child: Image.network(
              gif.previewUrl,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/first_column_inner_routes.dart';
import 'package:twake_chat/pages/chat_blank/chat_blank_style.dart';
import 'package:twake_chat/pages/chat_blank/chat_qr_code.dart';
import 'package:twake_chat/presentation/mixins/go_to_group_chat_mixin.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/extension/build_context_extension.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class ChatBlank extends StatelessWidget {
  const ChatBlank({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Add invisible appbar to make status bar on Android tablets bright.
      backgroundColor: LinagoraSysColors.material().onPrimary,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        elevation: 0,
        backgroundColor: LinagoraSysColors.material().onPrimary,
      ),
      extendBodyBehindAppBar: true,
      body: ValueListenableBuilder(
        valueListenable: Matrix.of(context).showToMBootstrap,
        builder: (context, showToMBootstrap, _) {
          if (showToMBootstrap) {
            return const SizedBox.shrink();
          }
          return ValueListenableBuilder(
            valueListenable: Matrix.of(context).showQrCodeDownload,
            builder: (context, showQrCodeDownload, _) {
              if (showQrCodeDownload &&
                  AppConfig.qrCodeDownloadUrl.isNotEmpty) {
                return const ChatQrCode();
              }
              return _ChatBlankNotChat(context: context);
            },
          );
        },
      ),
    );
  }
}

class _ChatBlankNotChat extends StatelessWidget {
  const _ChatBlankNotChat({required this.context});

  final BuildContext context;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Center(
          child: Hero(
            tag: 'info-logo',
            child: SvgPicture.asset(
              Assets.images.icMascotNoChat.path,
              width: ChatBlankStyle.mascotSize,
              height: ChatBlankStyle.mascotSize,
            ),
          ),
        ),
        Padding(
          padding: ChatBlankStyle.elementsPadding,
          child: Text(
            L10n.of(context)!.notInAChatYet,
            style: Theme.of(
              context,
            ).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
        ),
        _ChatBlankRichText(context: context),
      ],
    );
  }
}

class _ChatBlankRichText extends StatelessWidget with GoToGroupChatMixin {
  const _ChatBlankRichText({required this.context});

  final BuildContext context;

  @override
  Widget build(BuildContext context) {
    return RichText(
      textScaler: MediaQuery.textScalerOf(context),
      textAlign: TextAlign.center,
      text: TextSpan(children: _buildInlineSpans(context)),
    );
  }

  List<InlineSpan> _buildInlineSpans(BuildContext context) {
    final List<InlineSpan> inlineSpans = L10n.of(context)!.blankChatTitle
        .splitMapJoinToList<InlineSpan>(
          RegExp(r'#EditIcon#'),
          onMatch: (_) => _buildIconTitle(context),
          onNonMatch: (text) =>
              TextSpan(text: text, style: ChatBlankStyle.textStyle(context)),
        );
    return inlineSpans;
  }

  WidgetSpan _buildIconTitle(BuildContext context) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: MenuAnchor(
        menuChildren: [
          MenuItemButton(
            leadingIcon: const Icon(Icons.chat),
            onPressed: goToNewPrivateChat,
            child: Text(
              L10n.of(context)!.newDirectMessage,
              style: PopupMenuWidgetStyle.defaultItemTextStyle(context),
            ),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.group),
            onPressed: () => goToNewGroupChat(innerNavigatorContext()),
            child: Text(
              L10n.of(context)!.newGroupChat,
              style: PopupMenuWidgetStyle.defaultItemTextStyle(context),
            ),
          ),
        ],
        style: MenuStyle(
          alignment: Alignment.topLeft,
          backgroundColor: WidgetStatePropertyAll(
            PopupMenuWidgetStyle.defaultMenuColor(context),
          ),
        ),
        builder: (context, menuController, _) {
          return InkWell(
            onTap: () => menuController.open(),
            child: Icon(
              Icons.mode_edit_outline_outlined,
              size: ChatBlankStyle.iconSize,
              color: Theme.of(context).primaryColor,
            ),
          );
        },
      ),
    );
  }

  bool get goRouteAvailableInFirstColumn =>
      FirstColumnInnerRoutes.instance.goRouteAvailableInFirstColumn();

  BuildContext innerNavigatorContext() {
    if (!goRouteAvailableInFirstColumn) {
      return FirstColumnInnerRoutes
          .innerNavigatorNotOneColumnKey
          .currentState!
          .context;
    } else {
      return FirstColumnInnerRoutes
          .innerNavigatorOneColumnKey
          .currentState!
          .context;
    }
  }

  void goToNewPrivateChat() {
    if (!goRouteAvailableInFirstColumn) {
      innerNavigatorContext().pushInner('innernavigator/newprivatechat');
    } else {
      const NewPrivateChatRoute().push(innerNavigatorContext());
    }
  }
}

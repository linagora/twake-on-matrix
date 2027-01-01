import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/presentation/multiple_account/twake_chat_presentation_account.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:linagora_design_flutter/multiple_account/models/twake_presentation_account.dart';
import 'package:matrix/matrix.dart';

extension AccountProfileExtension on AccountProfile {
  TwakeChatPresentationAccount toTwakeChatPresentationAccount({
    required Client client,
    required String? activeUserId,
  }) {
    return TwakeChatPresentationAccount(
      clientAccount: client,
      accountId: userId,
      accountName: displayName ?? '',
      avatar: Avatar(mxContent: avatarUrl, name: displayName ?? ''),
      accountActiveStatus: userId == activeUserId
          ? AccountActiveStatus.active
          : AccountActiveStatus.inactive,
    );
  }
}

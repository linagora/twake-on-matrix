import '../../data/datasource_impl/thread/thread_account.dart';

abstract final class ServerPushRules {
  static const notify = <Object?>['notify'];
  static const highlight = <Object?>[
    'notify',
    {'set_tweak': 'highlight'},
  ];

  static const override = [
    {
      'rule_id': '.m.rule.member_event',
      'default': true,
      'enabled': true,
      'conditions': [
        {'kind': 'event_match', 'key': 'type', 'pattern': 'm.room.member'},
      ],
      'actions': <Object?>[],
    },
    {
      'rule_id': '.m.rule.is_user_mention',
      'default': true,
      'enabled': true,
      'conditions': [
        {
          'kind': 'event_property_contains',
          'key': r'content.m\.mentions.user_ids',
          'value': threadOwner,
        },
      ],
      'actions': highlight,
    },
    {
      'rule_id': '.m.rule.contains_display_name',
      'default': true,
      'enabled': true,
      'conditions': [
        {'kind': 'contains_display_name'},
      ],
      'actions': highlight,
    },
  ];

  static const underride = [
    {..._directChat, 'actions': notify},
    ..._groupChat,
  ];

  static const underrideWithDirectChatsOff = [
    {..._directChat, 'actions': <Object?>[]},
    ..._groupChat,
  ];

  static const _directChat = {
    'rule_id': '.m.rule.room_one_to_one',
    'default': true,
    'enabled': true,
    'conditions': [
      {'kind': 'room_member_count', 'is': '2'},
      {'kind': 'event_match', 'key': 'type', 'pattern': 'm.room.message'},
    ],
  };

  static const _groupChat = [
    {
      'rule_id': '.m.rule.message',
      'default': true,
      'enabled': true,
      'conditions': [
        {'kind': 'event_match', 'key': 'type', 'pattern': 'm.room.message'},
      ],
      'actions': notify,
    },
    {
      'rule_id': '.m.rule.encrypted',
      'default': true,
      'enabled': true,
      'conditions': [
        {'kind': 'event_match', 'key': 'type', 'pattern': 'm.room.encrypted'},
      ],
      'actions': notify,
    },
  ];
}

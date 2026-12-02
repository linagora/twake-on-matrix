import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/domain/personalization/room_sections.dart';
import 'package:twake_chat/domain/spaces/room_list_entry.dart';
import 'package:twake_chat/domain/spaces/space_models.dart';
import 'package:twake_chat/domain/spaces/space_tree.dart';

/// A space and what it holds: nothing to fold, shown or hidden.
enum SpaceFold { none, open, folded }

/// One line of the room list.
sealed class RoomListRow {
  const RoomListRow({required this.key, required this.depth});

  final String key;
  final int depth;
}

/// A room of the user. A pinned channel shows twice: on top and in its space.
class RoomListRoomRow extends RoomListRow {
  const RoomListRoomRow(this.entry, {required super.key, super.depth = 0});

  final RoomListEntry entry;
}

/// A space of the user, with what it counts: a folded one adds the rooms under
/// it.
class RoomListSpaceRow extends RoomListRow {
  const RoomListSpaceRow(
    this.entry, {
    required super.key,
    required super.depth,
    required this.fold,
    required this.roomCount,
    required this.unreadCount,
  });

  final RoomListEntry entry;
  final SpaceFold fold;

  /// The joined rooms under it at any depth, folded or not.
  final int roomCount;
  final int unreadCount;
}

/// A sub-space the user may join, under its space.
class RoomListJoinableRow extends RoomListRow {
  RoomListJoinableRow(
    this.subspace, {
    required this.parentSpaceId,
    required super.depth,
  }) : super(key: 'joinable:$parentSpaceId:${subspace.roomId}');

  final SpaceChannel subspace;
  final String parentSpaceId;
}

/// The line that adds a room to an open top space, after all it holds.
class RoomListAddRow extends RoomListRow {
  RoomListAddRow(this.spaceId, {required super.depth})
    : super(key: 'add:$spaceId');

  final String spaceId;
}

/// The title of a section of the room order « sections ».
class RoomListSectionTitleRow extends RoomListRow {
  RoomListSectionTitleRow(this.kind)
    : super(key: 'section:${kind.name}', depth: 0);

  final RoomSectionKind kind;
}

/// The list as it shows: the pinned rooms, then every room by its place in
/// [visible], each space with its rooms under it, at the place of its most
/// recent room.
List<RoomListRow> buildRoomListRows(
  List<RoomListEntry> visible, {
  Set<String> foldedSpaceIds = const {},
  Map<String, List<SpaceChannel>> joinableBySpace = const {},
  bool showsAddRows = true,
}) {
  final (:pinned, :placed) = _arrange(
    visible,
    foldedSpaceIds,
    joinableBySpace,
    showsAddRows,
  );
  return [...pinned, ...placed];
}

/// The list in the room order « sections »: the pinned rooms first, as in
/// [buildRoomListRows], then each section after its title row. The spaces keep
/// their rooms under them; a room in a space is not listed again.
List<RoomListRow> buildSectionedRoomListRows(
  List<RoomListEntry> visible, {
  Set<String> foldedSpaceIds = const {},
  Map<String, List<SpaceChannel>> joinableBySpace = const {},
  bool showsAddRows = true,
}) {
  final byId = {for (final entry in visible) entry.id: entry};
  bool inSpace(RoomListEntry entry) =>
      !entry.isDirect && parentSpaceOf(entry, byId) != null;
  final (:pinned, placed: spaces) = _arrange(
    [
      for (final entry in visible)
        if (entry.isFavourite || entry.isSpace || inSpace(entry)) entry,
    ],
    foldedSpaceIds,
    joinableBySpace,
    showsAddRows,
  );
  final sections = roomSections([
    for (final entry in visible)
      if (!entry.isFavourite && !inSpace(entry)) entry,
  ], RoomOrder.sections);
  return [
    ...pinned,
    for (final section in sections) ...[
      RoomListSectionTitleRow(section.kind!),
      if (section.kind == RoomSectionKind.spaces)
        ...spaces
      else
        for (final entry in section.entries)
          RoomListRoomRow(entry, key: entry.id),
    ],
  ];
}

({List<RoomListRow> pinned, List<RoomListRow> placed}) _arrange(
  List<RoomListEntry> visible,
  Set<String> foldedSpaceIds,
  Map<String, List<SpaceChannel>> joinableBySpace,
  bool showsAddRows,
) {
  final byId = {for (final entry in visible) entry.id: entry};
  final indexOf = {
    for (final (index, entry) in visible.indexed) entry.id: index,
  };
  List<RoomListRow> spaceRows(SpaceNode node) =>
      _spaceRows(node, 0, foldedSpaceIds, joinableBySpace, showsAddRows);
  // A pinned room stays in its space: the space keeps all its channels.
  final arranged = arrangeRooms([
    for (final entry in visible)
      if (!entry.isFavourite ||
          entry.isSpace ||
          parentSpaceOf(entry, byId) != null)
        entry,
  ]);

  final pinned = <RoomListRow>[
    for (final entry in visible)
      if (entry.isFavourite && !entry.isSpace)
        RoomListRoomRow(entry, key: 'pinned:${entry.id}'),
    for (final node in arranged.spaces)
      if (node.entry.isFavourite) ...spaceRows(node),
  ];

  int placeOf(SpaceNode node) => [
    node.entry,
    ...node.descendants,
  ].map((entry) => indexOf[entry.id]!).reduce((a, b) => a < b ? a : b);

  final placed = <(int, List<RoomListRow>)>[
    for (final node in arranged.spaces)
      if (!node.entry.isFavourite) (placeOf(node), spaceRows(node)),
    for (final entry in [...arranged.channels, ...arranged.directs])
      if (!entry.isFavourite)
        (indexOf[entry.id]!, [RoomListRoomRow(entry, key: entry.id)]),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  return (pinned: pinned, placed: [...placed.expand((item) => item.$2)]);
}

List<RoomListRow> _spaceRows(
  SpaceNode node,
  int depth,
  Set<String> foldedSpaceIds,
  Map<String, List<SpaceChannel>> joinableBySpace,
  bool showsAddRows,
) {
  // What the space listed a moment ago may be joined by now.
  final held = {for (final child in node.children) child.entry.id};
  final joinable = (joinableBySpace[node.entry.id] ?? const <SpaceChannel>[])
      .where((subspace) => !held.contains(subspace.roomId))
      .toList();
  final canFold = node.children.isNotEmpty || joinable.isNotEmpty;
  // With nothing to fold there is no chevron to open it again.
  final isOpen = !canFold || !foldedSpaceIds.contains(node.entry.id);
  // A pinned channel has its own badge on top: it is not counted twice.
  final counted = isOpen
      ? [node.entry]
      : [
          node.entry,
          ...node.descendants.where((e) => e.isSpace || !e.isFavourite),
        ];
  return [
    RoomListSpaceRow(
      node.entry,
      key: node.entry.id,
      depth: depth,
      roomCount: node.descendants.where((e) => !e.isSpace && e.isJoined).length,
      fold: !canFold
          ? SpaceFold.none
          : isOpen
          ? SpaceFold.open
          : SpaceFold.folded,
      unreadCount: counted.fold(0, (sum, e) => sum + e.unreadCount),
    ),
    if (isOpen) ...[
      for (final child in node.children)
        if (child.entry.isSpace)
          ..._spaceRows(
            child,
            depth + 1,
            foldedSpaceIds,
            joinableBySpace,
            showsAddRows,
          )
        else
          RoomListRoomRow(child.entry, key: child.entry.id, depth: depth + 1),
      for (final subspace in joinable)
        RoomListJoinableRow(
          subspace,
          parentSpaceId: node.entry.id,
          depth: depth + 1,
        ),
      if (showsAddRows && depth == 0 && node.entry.canAddChildren)
        RoomListAddRow(node.entry.id, depth: 1),
    ],
  ];
}

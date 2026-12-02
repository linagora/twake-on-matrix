import 'package:twake_chat/pages/contacts_tab/contacts_tab.dart';
import 'package:twake_chat/pages/new_private_chat/widget/loading_contact_widget.dart';
import 'package:flutter/material.dart';

class SliverLoadingContacts extends StatelessWidget {
  const SliverLoadingContacts({required this.controller, super.key});

  final ContactsTabController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.presentationContactNotifier,
        controller.presentationPhonebookContactNotifier,
        controller.presentationRecentContactNotifier,
      ]),
      builder: (context, _) {
        // Before the first result, an empty search box waits instead of
        // showing the empty state.
        final waiting =
            controller.isLoadingContacts ||
            (controller.isWaitingContacts &&
                controller.textEditingController.text.isEmpty);
        if (waiting && !controller.hasVisibleContacts) {
          return const SliverToBoxAdapter(child: LoadingContactWidget());
        }
        return const SliverToBoxAdapter();
      },
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/widgets.dart';

/// Long press on a channel: favorite, or out of sight (FAV-01, DIR-08).
Future<void> showChannelSheet(BuildContext context, ChannelRow channel) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 640),
  builder: (_) => Consumer(
    builder: (c, ref, _) {
      final l = c.l10n;
      final db = ref.read(databaseProvider);
      final profile = ref.read(activeProfileIdProvider);
      final favorite = ref
          .watch(favoriteKeysProvider(channel.accountId))
          .contains(favoriteKey(ContentKind.live, channel.externalId));
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(splitDisplayName(channel.name).title, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ListTile(
              autofocus: true,
              leading: Icon(favorite ? Icons.heart_broken_outlined : Icons.favorite_border),
              title: Text(favorite ? l.removeFavorite : l.addFavorite),
              onTap: () async {
                Navigator.pop(c);
                final added = await db.toggleFavorite(profile, channel.accountId, ContentKind.live, channel.externalId);
                if (context.mounted) showMessage(context, added ? l.favoriteAdded : l.favoriteRemoved);
              },
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: Text(l.hideChannel),
              onTap: () async {
                Navigator.pop(c);
                await db.hideChannel(profile, channel);
                if (context.mounted) showMessage(context, l.channelHidden);
              },
            ),
          ],
        ),
      );
    },
  ),
);

import 'package:waves/features/threads/presentation/thread_feed/widgets/post_counts.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:waves/core/common/widgets/buttons/bookmark_button.dart';
import 'package:waves/core/common/widgets/icon_with_text.dart';
import 'package:waves/core/routes/routes.dart';
import 'package:waves/features/threads/models/thread_feeds/thread_feed_model.dart';
import 'package:waves/features/threads/presentation/thread_feed/controller/thread_feed_controller.dart';
import 'package:waves/features/threads/presentation/thread_feed/widgets/thread_earnings.dart';
import 'package:waves/features/threads/presentation/thread_feed/widgets/vote_icon_button.dart';

class InteractionTile extends StatelessWidget {
  const InteractionTile(
      {this.hideCommentInfo = false,
      this.showVoteAndComment = true,
      this.showVoteAndCommentCount = true,
      super.key,
      required this.item,
      this.removeCommentGesture = false});

  final ThreadFeedModel item;
  final bool hideCommentInfo;
  final bool showVoteAndComment;
  final bool showVoteAndCommentCount;
  final bool removeCommentGesture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _extraRow(theme, context);
  }

  Widget _extraRow(ThemeData theme, BuildContext context) {
    final controller = context.read<ThreadFeedController>();
    final bookmarkProvider = controller.bookmarkProvider;
    final iconColor = theme.primaryColorDark.withOpacity(0.8);
    const iconGap = 5.0;
    const borderRadius = BorderRadius.all(Radius.circular(40));
    final rowChildren = <Widget>[];

    void addSpacer() {
      if (rowChildren.isNotEmpty) {
        rowChildren.add(gap());
      }
    }

    if (showVoteAndComment) {
      rowChildren.add(
        VoteIconButton(
          item: item,
          iconColor: iconColor,
          iconGap: iconGap,
          textStyle: style(theme),
          showCount: showVoteAndCommentCount,
        ),
      );
    }

    if (item.pendingPayoutValue != null) {
      addSpacer();
      rowChildren.add(
        ThreadEarnings(
          pendingPayoutvalue: item.pendingPayoutValue,
          iconColor: iconColor,
          iconGap: iconGap,
          textStyle: style(theme),
        ),
      );
    }

    if (showVoteAndComment && !hideCommentInfo) {
      addSpacer();
      rowChildren.add(
        IconWithText(
          onTap: () {
            if (!removeCommentGesture) {
              context.pushNamed(Routes.commentDetailView, extra: item);
            }
          },
          icon: Icons.comment,
          iconColor: iconColor,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          text:
              showVoteAndCommentCount ? "${item.children ?? 0}" : null,
          iconGap: iconGap,
          textStyle: style(theme),
        ),
      );
    }

    addSpacer();
    rowChildren.add(
      IconWithText(
        onTap: () {
          Share.share(PostCounts.link(
              category: item.category, author: item.author, permlink: item.permlink));
        },
        borderRadius: borderRadius,
        icon: Icons.share,
        iconColor: iconColor,
      ),
    );

    addSpacer();
    rowChildren.add(
      BookmarkButton(
          borderRadius: borderRadius,
          iconColor: iconColor,
          isBookmarked: bookmarkProvider.isBookmarkPresent(item.idString),
          onAdd: () {
            bookmarkProvider.addBookmark(item.idString, item);
          },
          onRemove: () {
            bookmarkProvider.removeBookmark(item.idString);
          },
          toastType: '${item.author}/${item.permlink}'),
    );

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: rowChildren,
      ),
    );
  }

  Gap gap() {
    return const Gap(20);
  }

  TextStyle style(ThemeData theme) {
    return theme.textTheme.labelLarge!
        .copyWith(color: theme.primaryColorDark.withOpacity(0.8));
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:waves/features/threads/models/post_detail/upvote_model.dart';
import 'package:waves/features/threads/models/thread_feeds/thread_feed_model.dart';
import 'package:waves/features/threads/presentation/thread_feed/widgets/vote_icon_button.dart';
import 'package:waves/features/user/view/user_controller.dart';

class SignedIn extends ChangeNotifier implements UserController {
  @override
  String? get userName => 'me';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ThreadFeedModel wave({required int netVotes, List<ActiveVoteModel>? votes}) => ThreadFeedModel.fromJson({
      'post_id': 1, 'author': 'a', 'permlink': 'p', 'category': '', 'title': '', 'body': 'hi',
      'created': '2026-12-05T10:00:00', 'net_votes': netVotes,
    }).copyWith(activeVotes: votes);

void main() {
  Widget host(ThreadFeedModel item) => ChangeNotifierProvider<UserController>.value(
        value: SignedIn(),
        child: MaterialApp(home: Scaffold(body: VoteIconButton(item: item))),
      );

  testWidgets('after the feed reloads with net_votes that include this vote, it is not counted twice', (tester) async {
    // as refreshOnUpvote leaves it: this vote added to a Waves item that had 7
    await tester.pumpWidget(host(wave(netVotes: 7, votes: const [ActiveVoteModel(voter: 'me', percent: 10000)])));
    expect(find.text('8'), findsOneWidget);
    // the reload 5 s later: the Waves feed counts the vote itself, and gives no voters
    await tester.pumpWidget(host(wave(netVotes: 8)));
    expect(find.text('8'), findsOneWidget);
    expect(find.text('9'), findsNothing);
  });

  testWidgets('a reload that does not count this vote yet keeps it', (tester) async {
    await tester.pumpWidget(host(wave(netVotes: 7, votes: const [ActiveVoteModel(voter: 'me', percent: 10000)])));
    expect(find.text('8'), findsOneWidget);
    // the Waves feed has not seen the vote yet
    await tester.pumpWidget(host(wave(netVotes: 7)));
    expect(find.text('8'), findsOneWidget);
  });
}

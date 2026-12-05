import 'package:flutter_test/flutter_test.dart';
import 'package:waves/features/threads/models/thread_feeds/thread_feed_model.dart';
import 'package:waves/features/threads/models/post_detail/upvote_model.dart';
import 'package:waves/features/threads/presentation/thread_feed/widgets/post_counts.dart';

void main() {
  group('the vote count', () {
    test('with the voters known (chain reads), it is how many there are', () {
      expect(PostCounts.votes(votersKnown: true, netVotes: 7, shown: 3), 3);
    });

    test('a Waves feed item carries no voters, only net_votes: that is shown, not 0', () {
      expect(PostCounts.votes(votersKnown: false, netVotes: 7, shown: 0), 7);
    });

    test('a vote added here on such an item counts on top', () {
      expect(PostCounts.votes(votersKnown: false, netVotes: 7, shown: 1), 8);
    });

    test('the total is clamped, not the baseline: -1 and an upvote added here is 0', () {
      expect(PostCounts.votes(votersKnown: false, netVotes: -1, shown: 1), 0);
    });

    test('neither known: the votes added here', () {
      expect(PostCounts.votes(votersKnown: false, netVotes: null, shown: 1), 1);
    });
  });

  test('a feed item saved on the device keeps its net_votes', () {
    final ThreadFeedModel item = ThreadFeedModel.fromJson({
      'post_id': 1,
      'author': 'a',
      'permlink': 'p',
      'category': '',
      'title': '',
      'body': 'hi',
      'created': '2026-12-05T10:00:00',
      'net_votes': 7,
    });
    expect(item.netVotes, 7);
    expect(ThreadFeedModel.fromJson(item.toJson()).netVotes, 7);
  });

  test('after the feed adds this vote to a Waves item (as refreshOnUpvote does), the count is net_votes + 1, also once saved', () {
    final ThreadFeedModel item = ThreadFeedModel.fromJson({
      'post_id': 1, 'author': 'a', 'permlink': 'p', 'category': '', 'title': '', 'body': 'hi',
      'created': '2026-12-05T10:00:00', 'net_votes': 7,
    });
    expect(item.votersKnown, isFalse, reason: 'a Waves feed item comes without its voters');
    final ThreadFeedModel voted = item.copyWith(activeVotes: [ActiveVoteModel(voter: 'me', percent: 10000, rshares: 0, weight: 0, reputation: 0)]);
    int count(ThreadFeedModel m) =>
        PostCounts.votes(votersKnown: m.votersKnown, netVotes: m.netVotes, shown: m.activeVotes?.length ?? 0);
    expect(count(voted), 8);
    expect(count(ThreadFeedModel.fromJson(voted.toJson())), 8);
  });

  test('a chain read lists its voters: that list is the count', () {
    final ThreadFeedModel item = ThreadFeedModel.fromJson({
      'post_id': 1, 'author': 'a', 'permlink': 'p', 'category': 'hive-1', 'title': '', 'body': 'hi',
      'created': '2026-12-05T10:00:00', 'net_votes': 1,
      'active_votes': [
        {'voter': 'x', 'percent': 10000, 'rshares': 1, 'weight': 1, 'reputation': 0},
        {'voter': 'y', 'percent': -10000, 'rshares': -1, 'weight': 1, 'reputation': 0},
      ],
    });
    expect(item.votersKnown, isTrue);
    expect(ThreadFeedModel.fromJson(item.toJson()).votersKnown, isTrue);
  });

  group('the share link', () {
    test('with a category, as before', () {
      expect(PostCounts.link(category: 'hive-1', author: 'a', permlink: 'p'), 'https://ecency.com/hive-1/@a/p');
    });

    test('a Waves feed item has no category: no empty path segment', () {
      expect(PostCounts.link(category: '', author: 'a', permlink: 'p'), 'https://ecency.com/@a/p');
    });
  });
}

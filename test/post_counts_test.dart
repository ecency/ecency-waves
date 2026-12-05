import 'package:flutter_test/flutter_test.dart';
import 'package:waves/features/threads/models/thread_feeds/thread_feed_model.dart';
import 'package:waves/features/threads/presentation/thread_feed/widgets/post_counts.dart';

void main() {
  group('the vote count', () {
    test('with the voters known (chain reads), it is how many there are', () {
      expect(PostCounts.votes(knownVoters: 3, netVotes: 7, shown: 3), 3);
    });

    test('a Waves feed item carries no voters, only net_votes: that is shown, not 0', () {
      expect(PostCounts.votes(knownVoters: 0, netVotes: 7, shown: 0), 7);
    });

    test('a vote added here on such an item counts on top', () {
      expect(PostCounts.votes(knownVoters: 0, netVotes: 7, shown: 1), 8);
    });

    test('neither known: the votes added here', () {
      expect(PostCounts.votes(knownVoters: 0, netVotes: null, shown: 1), 1);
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

  group('the share link', () {
    test('with a category, as before', () {
      expect(PostCounts.link(category: 'hive-1', author: 'a', permlink: 'p'), 'https://ecency.com/hive-1/@a/p');
    });

    test('a Waves feed item has no category: no empty path segment', () {
      expect(PostCounts.link(category: '', author: 'a', permlink: 'p'), 'https://ecency.com/@a/p');
    });
  });
}

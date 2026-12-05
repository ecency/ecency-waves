import 'package:flutter_test/flutter_test.dart';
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

  group('the share link', () {
    test('with a category, as before', () {
      expect(PostCounts.link(category: 'hive-1', author: 'a', permlink: 'p'), 'https://ecency.com/hive-1/@a/p');
    });

    test('a Waves feed item has no category: no empty path segment', () {
      expect(PostCounts.link(category: '', author: 'a', permlink: 'p'), 'https://ecency.com/@a/p');
    });
  });
}

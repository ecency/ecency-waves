/// How many votes to show for a post, and its link on ecency.com.
class PostCounts {
  PostCounts._();

  /// [votersKnown]: the post came with its voters (a chain read); [shown]: the voter list on screen, which holds the
  /// votes added here as well. A Waves feed item comes without voters, only `net_votes`: the count starts there.
  static int votes({required bool votersKnown, required int? netVotes, required int shown}) {
    if (votersKnown || netVotes == null) return shown;
    final int total = netVotes + shown;
    return total < 0 ? 0 : total;
  }

  /// A Waves feed item has no category: the link leaves the segment out.
  static String link({required String category, required String author, required String permlink}) =>
      category.isEmpty
          ? 'https://ecency.com/@$author/$permlink'
          : 'https://ecency.com/$category/@$author/$permlink';
}

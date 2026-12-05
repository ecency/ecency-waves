/// How many votes to show for a post, and its link on ecency.com.
class PostCounts {
  PostCounts._();

  /// [knownVoters]: the post's voters as read from the chain; [shown]: the voter list on screen, which holds the
  /// votes added here as well. A Waves feed item comes without voters, only `net_votes`: the count starts there.
  static int votes({required int knownVoters, required int? netVotes, required int shown}) {
    if (knownVoters > 0 || netVotes == null) return shown;
    return (netVotes < 0 ? 0 : netVotes) + shown;
  }

  /// A Waves feed item has no category: the link leaves the segment out.
  static String link({required String category, required String author, required String permlink}) =>
      category.isEmpty
          ? 'https://ecency.com/@$author/$permlink'
          : 'https://ecency.com/$category/@$author/$permlink';
}

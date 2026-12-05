import 'package:flutter_test/flutter_test.dart';
import 'package:waves/core/services/data_service/api_service.dart';

void main() {
  test('bridge.get_discussion answers one map of every post keyed author/permlink: all of them are read', () {
    // the shape api.hive.blog answers today (a wave container and its replies, each with stats)
    final Map<String, dynamic> result = {
      'ecency.waves/waves-1': {
        'author': 'ecency.waves', 'permlink': 'waves-1', 'depth': 0,
        'stats': {'gray': false, 'hide': false},
      },
      'alice/re-1': {
        'author': 'alice', 'permlink': 're-1', 'depth': 1, 'parent_permlink': 'waves-1',
        'stats': {'gray': true, 'hide': false},
      },
      'bob/re-2': {
        'author': 'bob', 'permlink': 're-2', 'depth': 1, 'parent_permlink': 'waves-1',
        'stats': {'gray': false, 'hide': false},
      },
    };
    final List<dynamic> entries = ApiService.discussionEntries(result);
    expect(entries.map((e) => '${e['author']}/${e['permlink']}'),
        unorderedEquals(['ecency.waves/waves-1', 'alice/re-1', 'bob/re-2']));
    expect(entries.every((e) => e['stats'] != null), isTrue,
        reason: 'the muted and greyed flags come with them, so the feed can hide what it should');
  });

  test('a list result is read as before', () {
    expect(ApiService.discussionEntries([
      {'author': 'a', 'permlink': 'p'}
    ]), hasLength(1));
  });
}

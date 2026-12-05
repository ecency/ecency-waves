import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:waves/core/locales/locale_text.dart';

const String channel = 'bridge';
const platform = MethodChannel(channel);

/// How long a call to the signing page may take. The page never answers when its scripts did not load (offline at
/// start, a CDN down); without a limit the action's spinner stayed forever.
const Duration bridgeAnswerLimit = Duration(seconds: 60);

/// The signing page did not answer within [bridgeAnswerLimit]. The outcome is unknown: the page may still send it,
/// so the user is told to check before trying again rather than that it failed.
class BridgeTimeoutException implements Exception {
  @override
  String toString() => LocaleText.bridgeNoAnswer;
}

/// [method] on the signing page, failing with [BridgeTimeoutException] after [bridgeAnswerLimit]. Not for a
/// transfer: one that went through slowly would be reported as failed, and a retry would pay twice.
Future<String> _ask(String method, Map<String, dynamic> arguments) async {
  final Object? response = await platform
      .invokeMethod<Object?>(method, arguments)
      .timeout(bridgeAnswerLimit, onTimeout: () => throw BridgeTimeoutException());
  return response as String;
}

Future<String> runThisJS_(String jsCode) async {
  final String reqId = 'runThisJS_${DateTime.now().toIso8601String()}';
  final String response = await _ask('runThisJS', {
    'id': reqId,
    'jsCode': jsCode,
  });
  return response;
}

Future<String> getRedirectUriDataFromPlatform(String username) async {
  final String id = 'getRedirectUriData_${DateTime.now().toIso8601String()}';
  final String response = await _ask('getRedirectUriData', {
    'id': id,
    'username': username,
  });
  return response;
}

Future<String> getDecryptedHASTokenFromPlatform(
    String username, String encryptedData, String authKey) async {
  final String id = 'getDecryptedHASToken_${DateTime.now().toIso8601String()}';
  final String response = await _ask('getDecryptedHASToken', {
    'id': id,
    'username': username,
    'encryptedData': encryptedData,
    'authKey': authKey,
  });
  return response;
}

Future<String> validatePostingKeyFromPlatform(
  String username,
  String postingKey,
  String account,
) async {
  final String id = 'validatePostingKey${DateTime.now().toIso8601String()}';
  final String response = await platform.invokeMethod('validatePostingKey', {
    'id': id,
    'username': username,
    'postingKey': postingKey,
    'account': account,
  });
  return response;
}

Future<String> commentOnContentFromPlatform(
  String username,
  String author,
  String parentPermlink,
  String permlink,
  String comment,
  List<String> tags,
  String? postingKey,
  String? authKey,
  String? token,
) async {
  final String id = 'commentOnContent${DateTime.now().toIso8601String()}';
  final String response = await platform.invokeMethod('commentOnContent', {
    'id': id,
    'username': username,
    'author': author,
    'parentPermlink': parentPermlink,
    'permlink': permlink,
    'comment': base64.encode(utf8.encode(comment)),
    'tags': tags,
    'postingKey': postingKey ?? '',
    'token': token ?? '',
    'authKey': authKey ?? '',
  });
  return response;
}

Future<String> voteContentFromPlatform(
  String username,
  String author,
  String permlink,
  int weight,
  String? postingKey,
  String? authKey,
  String? token,
) async {
  final String id = 'voteContent${DateTime.now().toIso8601String()}';
  final String response = await _ask('voteContent', {
    'id': id,
    'username': username,
    'author': author,
    'permlink': permlink,
    'weight': weight,
    'postingKey': postingKey ?? '',
    'token': token ?? '',
    'authKey': authKey ?? '',
  });
  return response;
}

Future<String> transferFromPlatform(
  String username,
  String to,
  String amount,
  String asset,
  String memo,
  String? postingKey,
  String? authKey,
  String? token,
) async {
  final String id = 'transfer${DateTime.now().toIso8601String()}';
  final String response = await platform.invokeMethod('transfer', {
    'id': id,
    'username': username,
    'to': to,
    'amount': amount,
    'asset': asset,
    'memo': memo,
    'postingKey': postingKey ?? '',
    'token': token ?? '',
    'authKey': authKey ?? '',
  });
  return response;
}

//ADD custom json support for vote poll support here

Future<String> getImageUploadProofWithPostingKeyFromPlatform(
  String username,
  String postingKey,
) async {
  final String id =
      'getImageUploadProofWithPostingKey${DateTime.now().toIso8601String()}';
  final String response =
      await _ask('getImageUploadProofWithPostingKey', {
    'id': id,
    'username': username,
    'postingKey': postingKey,
  });
  return response;
}

Future<String> muteUserFromPlatform(
  String username,
  String author,
  bool mute,
  String? postingKey,
  String? authKey,
  String? token,
) async {
  final String id = 'muteUser${DateTime.now().toIso8601String()}';
  final String response = await _ask('muteUser', {
    'id': id,
    'username': username,
    'author': author,
    'mute': mute,
    'postingKey': postingKey ?? '',
    'token': token ?? '',
    'authKey': authKey ?? '',
  });
  return response;
}

Future<String> setFollowStatusFromPlatform(
  String username,
  String author,
  bool follow,
  String? postingKey,
  String? authKey,
  String? token,
) async {
  final String id = 'followUser${DateTime.now().toIso8601String()}';
  final String response = await _ask('followUser', {
    'id': id,
    'username': username,
    'author': author,
    'follow': follow,
    'postingKey': postingKey ?? '',
    'token': token ?? '',
    'authKey': authKey ?? '',
  });
  return response;
}

Future<String> updateFollowStatusFromPlatform(
  String username,
  String author,
  bool follow,
  String? postingKey,
  String? authKey,
  String? token,
) async {
  return setFollowStatusFromPlatform(
    username,
    author,
    follow,
    postingKey,
    authKey,
    token,
  );
}

Future<String> castPollVoteFromPlatform(
  String username,
  String pollId,
  List<int> choices,
  String? postingKey,
  String? authKey,
  String? token,
) async {
  final String id = 'castPollVote${DateTime.now().toIso8601String()}';
  final String response = await _ask('castPollVote', {
    'id': id,
    'username': username,
    'pollId': pollId,
    'choices': choices,
    'postingKey': postingKey ?? '',
    'token': token ?? '',
    'authKey': authKey ?? ''
  });
  return response;
}

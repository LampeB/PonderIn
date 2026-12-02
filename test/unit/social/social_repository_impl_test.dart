// Layer U — SocialRepositoryImpl passes friend and leaderboard calls to the
// remote source unchanged, and answers every challenge call with "coming
// soon" until challenges exist.
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/data/datasources/remote/social_remote_datasource.dart';
import 'package:vocab_kr/data/repositories/social_repository_impl.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/friendship.dart';
import 'package:vocab_kr/domain/entities/leaderboard_entry.dart';

class _RecordingRemote extends Fake implements SocialRemoteDataSource {
  final calls = <String>[];

  @override
  Future<Result<List<AppUser>>> searchUsers(String query) async {
    calls.add('search $query');
    return const Success([]);
  }

  @override
  Future<List<Friendship>> getFriends() async {
    calls.add('friends');
    return const [];
  }

  @override
  Future<List<FriendRequest>> getPendingRequests() async {
    calls.add('pending');
    return const [];
  }

  @override
  Future<Result<void>> sendFriendRequest(String toUserId) async {
    calls.add('send $toUserId');
    return const Success(null);
  }

  @override
  Future<Result<void>> acceptFriendRequest(String requestId) async {
    calls.add('accept $requestId');
    return const Success(null);
  }

  @override
  Future<Result<void>> declineFriendRequest(String requestId) async {
    calls.add('decline $requestId');
    return const Success(null);
  }

  @override
  Future<Result<void>> removeFriend(String friendshipId) async {
    calls.add('remove $friendshipId');
    return const Success(null);
  }

  @override
  Future<Result<List<LeaderboardEntry>>> getLeaderboard({
    required LeaderboardPeriod period,
    int limit = 100,
  }) async {
    calls.add('board ${period.name} $limit');
    return const Success([]);
  }

  @override
  Future<Result<LeaderboardEntry?>> getMyRank(LeaderboardPeriod period) async {
    calls.add('rank ${period.name}');
    return const Success(null);
  }
}

void main() {
  late _RecordingRemote remote;
  late SocialRepositoryImpl repository;

  setUp(() {
    remote = _RecordingRemote();
    repository = SocialRepositoryImpl(remote);
  });

  test('friend and leaderboard calls reach the remote source', () async {
    expect(await repository.searchUsers('min'), isA<Success<List<AppUser>>>());
    expect(await repository.watchFriends().single, isEmpty);
    expect(await repository.watchPendingRequests().single, isEmpty);
    expect(await repository.sendFriendRequest('u2'), isA<Success<void>>());
    expect(await repository.acceptFriendRequest('r1'), isA<Success<void>>());
    expect(await repository.declineFriendRequest('r2'), isA<Success<void>>());
    expect(await repository.removeFriend('f1'), isA<Success<void>>());
    await repository.getLeaderboard(
      period: LeaderboardPeriod.weekly,
      friendsOnly: true,
      limit: 20,
    );
    await repository.getMyRank(LeaderboardPeriod.allTime);

    expect(remote.calls, [
      'search min',
      'friends',
      'pending',
      'send u2',
      'accept r1',
      'decline r2',
      'remove f1',
      'board weekly 20',
      'rank allTime',
    ]);
  });

  test('challenges are not available yet', () async {
    expect(await repository.watchChallenges().single, isEmpty);
    final results = [
      await repository.sendChallenge(toUserId: 'u2', listId: 'l1'),
      await repository.acceptChallenge('c1'),
      await repository.declineChallenge('c1'),
      await repository.submitChallengeScore('c1', 80),
    ];
    for (final result in results) {
      expect(result, isA<Failure<Object?>>());
      expect(
        (result as Failure<Object?>).exception.message,
        'Challenges coming soon',
      );
    }
    expect(remote.calls, isEmpty);
  });
}

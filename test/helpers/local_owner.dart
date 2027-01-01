// The owner of local data in tests. Since V1-04 the data providers read the
// local profile (`localOwnerIdProvider`), not the account: a test that used
// to sign a user in for its data gives that user's id as the local owner too.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/profile/first_launch_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';

/// A learner past the first launch screen: their starter lists are prepared.
final alreadyStarted = firstLaunchProvider.overrideWith(_AlreadyStarted.new);

class _AlreadyStarted extends FirstLaunchNotifier {
  @override
  Future<bool> build() async => false;
}

/// [user] as the account shown on screen and, by its id, as the local owner.
List<Override> signedInAs(AppUser? user) => [
  currentUserProvider.overrideWithValue(user),
  localOwnerIdProvider.overrideWithValue(user?.id),
  alreadyStarted,
];

/// The same, following a provider that tests switch between users.
List<Override> signedInFrom(ProviderListenable<AppUser?> user) => [
  currentUserProvider.overrideWith((ref) => ref.watch(user)),
  localOwnerIdProvider.overrideWith((ref) => ref.watch(user)?.id),
  alreadyStarted,
];

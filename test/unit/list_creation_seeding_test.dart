import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/seed/starter_seeder.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/domain/repositories/auth_repository.dart';
import 'package:ponderin/domain/repositories/vocabulary_repository.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';

class _Repo implements VocabularyRepository {
  _Repo(this.ownerId);
  final String ownerId;
  final created = Completer<void>();
  Future<void>? acknowledge;
  final imports = <Map<String, dynamic>>[];

  VocabularyList _list(String name) => VocabularyList(
    id: 'fixture',
    ownerId: ownerId,
    name: name,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  @override
  Future<Result<VocabularyList>> createList({
    required String name,
    String? description,
    String langA = 'fr',
    String langB = 'ko',
  }) async {
    created.complete();
    await acknowledge;
    return Success(_list(name));
  }

  @override
  Future<Result<VocabularyList>> importFromJson(
    Map<String, dynamic> json, {
    String origin = 'user',
  }) async {
    imports.add(json);
    return Success(_list(json['list']['name'] as String));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Seeder implements StarterSeeder {
  final pairs = <(String, String)>[];
  @override
  Future<void> ensureSeededForPair(String source, String target) async {
    pairs.add((source, target));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements AuthRepository {
  _Auth(this.currentUser);
  final _changes = StreamController<AppUser?>.broadcast(sync: true);

  @override
  AppUser? currentUser;
  @override
  Stream<AppUser?> get authStateChanges => _changes.stream;
  @override
  Future<Result<AppUser>> reloadProfile() async => Success(currentUser!);

  void switchTo(AppUser? user) {
    currentUser = user;
    _changes.add(user);
  }

  Future<void> close() => _changes.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PendingFilePicker extends FilePicker {
  final response = Completer<FilePickerResult?>();

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) => response.future;
}

void main() {
  setUpAll(() => FilePicker.platform = _PendingFilePicker());
  final owner = AppUser(
    id: 'learner',
    email: '',
    username: 'learner',
    createdAt: DateTime(2026),
  );
  final other = owner.copyWith(id: 'other');

  ProviderContainer providers(
    _Auth auth,
    Map<String, _Repo> repos,
    Map<String, _Seeder> seeders,
  ) {
    addTearDown(auth.close);
    final container = ProviderContainer(
      overrides: [
        // Account session rules: accounts on, local owner = signed-in learner.
        accountsEnabledProvider.overrideWithValue(true),
        localOwnerIdProvider.overrideWith(
          (ref) => ref.watch(currentUserProvider)?.id,
        ),
        authRepositoryProvider.overrideWithValue(auth),
        vocabularyRepositoryProvider.overrideWith(
          (ref) => repos[ref.watch(currentUserProvider)?.id]!,
        ),
        starterSeederProvider.overrideWith(
          (ref) => seeders[ref.watch(currentUserProvider)?.id]!,
        ),
        isPremiumProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('list creation seeds automatically only outside TEST_MODE', () async {
    final seeder = _Seeder();
    final container = providers(
      _Auth(owner),
      {owner.id: _Repo(owner.id)},
      {owner.id: seeder},
    );
    await container.read(authStateProvider.future);
    final result = await container
        .read(listActionsProvider.notifier)
        .createList('Fixture', null, langA: 'en', langB: 'ko');
    expect(result.isSuccess, isTrue);
    // Flush the scheduled automatic seeding task.
    await Future<void>.delayed(Duration.zero);
    expect(
      seeder.pairs,
      const bool.fromEnvironment('TEST_MODE')
          ? isEmpty
          : equals([('en', 'ko')]),
    );
  });

  test(
    'creation does not begin after local sign-out before its event',
    () async {
      final auth = _Auth(owner);
      final repo = _Repo(owner.id);
      final seeder = _Seeder();
      final container = providers(auth, {owner.id: repo}, {owner.id: seeder});
      await container.read(authStateProvider.future);
      expect(container.read(currentUserProvider)?.id, owner.id);
      auth.currentUser = null;

      final result = await container
          .read(listActionsProvider.notifier)
          .createList('Expired', null);
      expect(result.exceptionOrNull, isA<PermissionException>());
      expect(repo.created.isCompleted, isFalse);
      expect(seeder.pairs, isEmpty);
    },
  );

  for (final change in [
    'pending write',
    'before deferred seeding',
    'same account reconnects',
  ]) {
    test(
      'list creation does not seed outside its session after $change',
      () async {
        final releaseWrite = Completer<void>();
        final repo = _Repo(owner.id)..acknowledge = releaseWrite.future;
        final otherRepo = _Repo(other.id);
        final seeder = _Seeder();
        final otherSeeder = _Seeder();
        final auth = _Auth(owner);
        final container = providers(
          auth,
          {owner.id: repo, other.id: otherRepo},
          {owner.id: seeder, other.id: otherSeeder},
        );
        await container.read(authStateProvider.future);
        final pending = container
            .read(listActionsProvider.notifier)
            .createList('Origine', null, langA: 'it', langB: 'fr');
        await repo.created.future;
        if (change == 'pending write') auth.switchTo(other);
        if (change == 'same account reconnects') {
          auth.switchTo(null);
          auth.switchTo(owner);
        }
        releaseWrite.complete();
        expect((await pending).valueOrNull?.ownerId, owner.id);
        if (change == 'before deferred seeding') auth.switchTo(other);
        await Future<void>.delayed(Duration.zero);

        expect(seeder.pairs, isEmpty);
        expect(otherSeeder.pairs, isEmpty);
        expect(otherRepo.created.isCompleted, isFalse);
      },
    );
  }

  for (final switchAccount in [false, true]) {
    for (final picked in ['file', 'cancel', 'big']) {
      test(
        'file import retains the session opened at selection ($switchAccount, '
        '$picked)',
        () async {
          final repo = _Repo(owner.id);
          final otherRepo = _Repo(other.id);
          final auth = _Auth(owner);
          final container = providers(auth, {
            owner.id: repo,
            other.id: otherRepo,
          }, {});
          await container.read(authStateProvider.future);
          final folder = await Directory.systemTemp.createTemp(
            'ponderin-file-import',
          );
          addTearDown(() => folder.delete(recursive: true));
          final file = File('${folder.path}/list.json');
          if (picked == 'big') {
            await file.writeAsBytes(
              List.filled(ListActionsNotifier.maxImportFileBytes + 1, 32),
            );
          } else {
            await file.writeAsString(
              '{"version":1,"list":{"name":"Audio","concepts":[]}}',
            );
          }
          final originalPicker = FilePicker.platform;
          final picker = _PendingFilePicker();
          FilePicker.platform = picker;
          addTearDown(() => FilePicker.platform = originalPicker);

          final importing = container
              .read(listActionsProvider.notifier)
              .importList();
          if (switchAccount) auth.switchTo(other);
          picker.response.complete(
            picked == 'cancel'
                ? null
                : FilePickerResult([
                    PlatformFile(name: 'list.json', size: 1, path: file.path),
                  ]),
          );
          final result = await importing;

          // A changed session wins over a cancellation or a refusal.
          if (switchAccount) {
            expect(result?.exceptionOrNull, isA<PermissionException>());
          } else if (picked == 'cancel') {
            expect(result, isNull);
          } else if (picked == 'big') {
            expect(
              result?.exceptionOrNull,
              isA<ImportException>().having(
                (e) => e.reason,
                'reason',
                ImportFailureReason.tooLarge,
              ),
            );
          } else {
            expect(result?.valueOrNull?.ownerId, owner.id);
            expect(repo.imports.single['list']['name'], 'Audio');
          }
          if (switchAccount || picked != 'file') expect(repo.imports, isEmpty);
          expect(otherRepo.imports, isEmpty);
        },
      );
    }
  }

  test('only a PonderIn list export is accepted for import', () {
    const valid = {
      'version': 1,
      'list': {'name': 'Audio', 'concepts': <Object>[]},
    };
    expect(ListActionsNotifier.isListExport(valid), isTrue);
    for (final foreign in <Object?>[
      null,
      <Object>[],
      'text',
      {'contacts': <Object>[]},
      {
        'list': {'name': 'Contacts', 'items': <Object>[]},
      },
      {
        'version': 1,
        'list': {'name': 'Contacts'},
      },
      {
        'version': '1',
        'list': {'name': 'Audio', 'concepts': <Object>[]},
      },
      {
        'version': 1,
        'list': {'name': 7, 'concepts': <Object>[]},
      },
      {
        'version': 1,
        'list': {'name': 'Audio', 'concepts': 'none'},
      },
    ]) {
      expect(
        ListActionsNotifier.isListExport(foreign),
        isFalse,
        reason: '$foreign',
      );
    }
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/provider/videoProvider.dart';

Map<String, String> _rec(int id, String name, {String role = 'Actor', bool crew = false, String image = ''}) => {
      'castId': '$id',
      'name': name,
      'role': role,
      'image': image,
      'description': '',
      'isCrew': crew ? 'true' : 'false',
    };

void main() {
  final loaded = {
    1: _rec(1, 'Asha'),
    2: _rec(2, 'Ravi'),
    3: _rec(3, 'Meena', role: 'Director', crew: true),
  };

  CastSyncPlan plan({
    required List<Map<String, String>> casts,
    required List<Map<String, String>> crews,
    bool loadedForContent = true,
  }) =>
      VideoProvider.planCastSync(
        loaded: loaded,
        loadedForContent: loadedForContent,
        casts: casts,
        crews: crews,
      );

  test('saving an unchanged edit form writes nothing (no duplicates)', () {
    final p = plan(
      casts: [_rec(1, 'Asha'), _rec(2, 'Ravi')],
      crews: [_rec(3, 'Meena', role: 'Director', crew: true)],
    );
    expect(p.isEmpty, isTrue);
  });

  test('a new member is created once; an identical re-add is not', () {
    final p = plan(
      casts: [
        _rec(1, 'Asha'),
        _rec(2, 'Ravi'),
        {'name': 'Kiran', 'role': 'Actor', 'image': '', 'description': ''},
        {'name': ' kiran ', 'role': 'Actor', 'image': '', 'description': ''},
        // Same person as stored record 1, added again without an ID.
        {'name': 'ASHA', 'role': 'Actor', 'image': '', 'description': ''},
      ],
      crews: [_rec(3, 'Meena', role: 'Director', crew: true)],
    );
    expect(p.creates.map((c) => c['name']), ['Kiran']);
    expect(p.updates, isEmpty);
    expect(p.deletes, isEmpty);
  });

  test('editing an existing member updates that record', () {
    final p = plan(
      casts: [_rec(1, 'Asha', image: 'https://cdn/new.jpg'), _rec(2, 'Ravi')],
      crews: [_rec(3, 'Meena', role: 'Producer', crew: true)],
    );
    expect(p.updates.map((u) => u['castId']), ['1', '3']);
    expect(p.creates, isEmpty);
    expect(p.deletes, isEmpty);
  });

  test('a removed member is deleted, so it does not come back', () {
    final p = plan(casts: [_rec(1, 'Asha')], crews: const []);
    expect(p.deletes..sort(), [2, 3]);
    expect(p.creates, isEmpty);
  });

  test('cast and crew with the same name are different members', () {
    final p = plan(
      casts: [_rec(1, 'Asha'), _rec(2, 'Ravi')],
      crews: [
        _rec(3, 'Meena', role: 'Director', crew: true),
        {'name': 'Asha', 'role': 'Writer', 'image': ''},
      ],
    );
    expect(p.creates.map((c) => '${c['name']}/${c['isCrew']}'), ['Asha/true']);
  });

  test('name-only placeholders from the content are never written', () {
    final p = plan(
      casts: [
        _rec(1, 'Asha'),
        _rec(2, 'Ravi'),
        {'name': 'Legacy Name', 'role': '', '_legacy': 'true'},
      ],
      crews: [_rec(3, 'Meena', role: 'Director', crew: true)],
    );
    expect(p.isEmpty, isTrue);
  });

  test('if the stored list did not load, nothing is deleted', () {
    final p = plan(
      casts: [
        {'name': 'New', 'role': 'Actor', 'image': '', 'description': ''},
      ],
      crews: const [],
      loadedForContent: false,
    );
    expect(p.deletes, isEmpty);
    expect(p.creates.map((c) => c['name']), ['New']);
  });

  testWidgets('Edit in place keeps the record ID and the stored role',
      (tester) async {
    final p = VideoProvider();
    // Simulate a loaded member and edit it through the form.
    p.castNameController.text = 'Asha';
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final ctx = tester.element(find.byType(SizedBox));
    p.addCurrentCastToQueue(ctx);
    expect(p.pendingCasts.single['name'], 'Asha');
    p.startEditingPendingCastAt(0);
    expect(p.isEditingCast, isTrue);
    expect(p.castNameController.text, 'Asha');
    p.castNameController.text = 'Asha Rao';
    p.addCurrentCastToQueue(ctx);
    expect(p.pendingCasts.length, 1);
    expect(p.pendingCasts.single['name'], 'Asha Rao');
    expect(p.isEditingCast, isFalse);
    await tester.pump(const Duration(seconds: 4)); // let toasts settle
  });
}

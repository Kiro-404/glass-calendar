import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';
import 'package:glass_calendar/services/chat_tools.dart';
import 'package:glass_calendar/services/event_store.dart';

CalEvent ev(int id, String title) => CalEvent(
      id: id,
      title: title,
      start: DateTime(2026, 12, 10, 9),
      end: DateTime(2026, 12, 10, 10),
      category: Category.exam,
    );

void main() {
  setUp(() {
    EventStore.instance.debugSetItems([ev(1, 'Physics final'), ev(2, 'Chem lab')]);
    ChatTools.cancelDelete();
    ChatTools.beginTurn();
  });

  test('every declared tool has a permission, and delete is its own tier', () {
    for (final d in ChatTools.declarations) {
      expect(ChatTools.permissionOf(d['name'] as String), isNotNull,
          reason: '${d['name']} needs a permission');
    }
    expect(ChatTools.permissionOf('delete_event'), ToolPermission.delete);
    expect(ChatTools.permissionOf('list_events'), ToolPermission.read);
  });

  test('delete_event only PROPOSES: nothing is removed without confirmation',
      () async {
    final r = await ChatTools.run('delete_event', {'query': 'physics'});
    expect(r['status'], 'awaiting_user_confirmation');
    expect(ChatTools.pendingDelete.value?.id, 1);
    expect(EventStore.instance.byId(1), isNotNull,
        reason: 'the event must still exist until the user confirms');
    expect(EventStore.instance.all, hasLength(2));
  });

  test('cancelling a proposal deletes nothing', () async {
    await ChatTools.run('delete_event', {'query': 'physics'});
    ChatTools.cancelDelete();
    expect(ChatTools.pendingDelete.value, isNull);
    expect(EventStore.instance.byId(1), isNotNull);
  });

  test('ambiguous or unknown targets never create a proposal', () async {
    EventStore.instance.debugSetItems([ev(1, 'Lab A'), ev(2, 'Lab B')]);
    expect((await ChatTools.run('delete_event', {'query': 'lab'}))['status'],
        'ambiguous');
    expect((await ChatTools.run('delete_event', {'query': 'zzz'}))['status'],
        'not_found');
    expect(ChatTools.pendingDelete.value, isNull);
  });

  test('unknown tools are refused', () async {
    final r = await ChatTools.run('drop_database', {});
    expect(r['status'], 'error');
  });

  test('oversized arguments are refused', () async {
    final r = await ChatTools.run('delete_event', {'query': 'x' * 1000});
    expect(r['status'], 'error');
    expect(ChatTools.pendingDelete.value, isNull);
  });

  test('writes per turn are capped (prompt-injection flood)', () async {
    for (var i = 0; i < ChatTools.maxWritesPerTurn; i++) {
      await ChatTools.run('delete_event', {'query': 'physics'});
    }
    final r = await ChatTools.run('delete_event', {'query': 'physics'});
    expect(r['status'], 'error');
    // Reads are never blocked by the cap, and a new turn resets it.
    expect((await ChatTools.run('list_events', {'date_from': '2026-12-10'}))['status'],
        'ok');
    ChatTools.beginTurn();
    expect((await ChatTools.run('delete_event', {'query': 'physics'}))['status'],
        'awaiting_user_confirmation');
  });

  test('read results are labelled as untrusted data', () async {
    final r = await ChatTools.run('list_events', {'date_from': '2026-12-10'});
    expect(r['data_notice'], isA<String>());
  });
}

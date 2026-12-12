import 'package:ex_piliplus/services/followed_uploader_filter_debug.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('counts unique loaded comments including descendants only once', () {
    final reports = <int>[];
    final session = FollowedUploaderFilterDebug(enabled: () => true)
      ..attach(reports.add)
      ..completeInitialPage(() => [10, 11, 12, 10, 12, 0, -1]);
    expect(reports, [3]);
    session.completeInitialPage(() => [10, 11, 12, 13]);
    expect(reports, [
      3,
    ], reason: 'Pagination and refresh do not repeat a toast.');
    session.dispose();
  });

  test('first confirmed zero is reported once', () {
    final reports = <int>[];
    final session = FollowedUploaderFilterDebug(enabled: () => true)
      ..attach(reports.add)
      ..completeInitialPage(() => []);
    expect(reports, [0]);
    session.attach(reports.add);
    expect(reports, [0]);
    session.dispose();
  });

  test('disabled debugging does not calculate or publish a count', () {
    var enabled = false;
    final reports = <int>[];
    final session = FollowedUploaderFilterDebug(enabled: () => enabled)
      ..attach(reports.add)
      ..completeInitialPage(
        () => throw StateError('Must not traverse comments'),
      );
    enabled = true;
    session.completeInitialPage(() => [10]);
    expect(
      reports,
      isEmpty,
      reason: 'Enabling later does not notify old pages.',
    );
    session.dispose();
  });

  test('loading before the page attaches retains one summary', () {
    final reports = <int>[];
    final session = FollowedUploaderFilterDebug(enabled: () => true)
      ..completeInitialPage(() => [10, 11]);
    expect(reports, isEmpty);
    session.attach(reports.add);
    expect(reports, [2]);
    session.attach(reports.add);
    expect(reports, [2]);
    session.dispose();
  });

  test('detached page cannot receive a late response', () {
    final oldReports = <int>[];
    final newReports = <int>[];
    final session = FollowedUploaderFilterDebug(enabled: () => true)
      ..attach(oldReports.add)
      ..detach(oldReports.add)
      ..completeInitialPage(() => [10]);
    expect(oldReports, isEmpty);
    session.attach(newReports.add);
    expect(newReports, [1]);
    expect(oldReports, isEmpty);
    session.dispose();
  });

  test('disposal drops pending and future results', () {
    final reports = <int>[];
    FollowedUploaderFilterDebug(enabled: () => true)
      ..completeInitialPage(() => [10])
      ..dispose()
      ..attach(reports.add)
      ..completeInitialPage(() => [11]);
    expect(reports, isEmpty);
  });

  test('turning debug off before attachment drops the summary', () {
    var enabled = true;
    final reports = <int>[];
    final session = FollowedUploaderFilterDebug(enabled: () => enabled)
      ..completeInitialPage(() => [10]);
    enabled = false;
    session.attach(reports.add);
    enabled = true;
    session.attach(reports.add);
    expect(reports, isEmpty);
    session.dispose();
  });
}

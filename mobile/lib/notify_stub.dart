// Outside a browser (tests, desktop) there are no system notifications here; the
// in-app banner shows the reminder instead.

String notificationPermission() => 'unsupported';

Future<String> requestNotificationPermission() async => 'unsupported';

void showNotification(String title, String body) {}

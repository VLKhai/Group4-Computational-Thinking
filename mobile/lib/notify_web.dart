import 'dart:js_interop';

// Bridge to `window.pocketNotify` in web/index.html, which wraps the browser's
// Notification API and the reminder service worker (web/reminder_sw.js).
@JS('pocketNotify.permission')
external JSString _permission();

@JS('pocketNotify.request')
external JSPromise<JSString> _request();

@JS('pocketNotify.show')
external void _show(JSString title, JSString body);

/// 'granted', 'denied', 'default' or 'unsupported'.
String notificationPermission() {
  try {
    return _permission().toDart;
  } catch (_) {
    return 'unsupported';
  }
}

Future<String> requestNotificationPermission() async {
  try {
    return (await _request().toDart).toDart;
  } catch (_) {
    return 'unsupported';
  }
}

void showNotification(String title, String body) {
  try {
    _show(title.toJS, body.toJS);
  } catch (_) {
    // The in-app banner still shows the reminder.
  }
}

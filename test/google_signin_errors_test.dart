import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps_tracker_app/services/google_auth_service.dart';

/// Wording of the Google sign-in failure messages.
///
/// These matter because the login screen has nothing else to show the user: a
/// status-10 (DEVELOPER_ERROR) reply used to surface as the opaque
/// `Google sign-in failed: c2.d: 10:` because Play services obfuscates the
/// exception class name, and the real cause - an Android OAuth client that is
/// missing for this package/SHA-1 pair - was impossible to guess from it.
void main() {
  PlatformException signInFailed(String message) =>
      PlatformException(code: 'sign_in_failed', message: message);

  test('obfuscated Play services status 10 explains the OAuth client', () {
    // Exactly what google_sign_in rethrows on a device whose signing
    // certificate is not registered: "c2.d" is the R8-renamed ApiException.
    final text = GoogleAuthService.describeFailure(signInFailed('c2.d: 10: '));

    expect(text, contains('DEVELOPER_ERROR'));
    expect(text, contains(GoogleAuthService.androidPackageName));
    expect(text, contains(GoogleAuthService.debugSigningSha1));
    expect(text, contains('test user'));
    expect(text, isNot(contains('c2.d')));
  });

  test('the unobfuscated ApiException text is recognised too', () {
    final text = GoogleAuthService.describeFailure(signInFailed(
        'com.google.android.gms.common.api.ApiException: 10: '));

    expect(text, contains('DEVELOPER_ERROR'));
  });

  test('a bare trailing 10 counts as DEVELOPER_ERROR', () {
    expect(
      GoogleAuthService.isDeveloperError(
          signInFailed('com.google.android.gms.common.api.ApiException: 10')),
      isTrue,
    );
  });

  test('an explicit developer_error code is recognised', () {
    expect(
      GoogleAuthService.isDeveloperError(
          PlatformException(code: 'developer_error', message: 'whatever')),
      isTrue,
    );
  });

  test('other Play services status numbers stay unrecognised', () {
    // 8 = INTERNAL_ERROR, 12500 = access denied, 110 is not a status at all.
    for (final message in <String>['c2.d: 8: ', 'c2.d: 110: ', 'error: 210: ']) {
      expect(
        GoogleAuthService.isDeveloperError(signInFailed(message)),
        isFalse,
        reason: message,
      );
    }
    // Status 10 on a *different* plugin code must not be claimed either.
    expect(
      GoogleAuthService.isDeveloperError(
          PlatformException(code: 'channel-error', message: 'c2.d: 10: ')),
      isFalse,
    );
  });

  test('a network failure asks for a connection', () {
    expect(
      GoogleAuthService.describeFailure(
          PlatformException(code: 'network_error', message: 'no route')),
      contains('internet connection'),
    );
  });

  test('a cancelled picker is not reported as a failure', () {
    expect(
      GoogleAuthService.describeFailure(
          PlatformException(code: 'sign_in_canceled')),
      'Google sign-in was cancelled.',
    );
  });

  test('an access-denied reply points at the consent screen', () {
    final text = GoogleAuthService.describeFailure(
        PlatformException(code: 'sign_in_failed', message: 'access_denied'));

    expect(text, contains('consent screen'));
  });

  test('an unknown failure keeps the raw plugin message', () {
    final text = GoogleAuthService.describeFailure(
        PlatformException(code: 'unknown', message: 'boom'));

    expect(text, 'Google sign-in failed: boom');
  });

  group('failures that arrive without a PlatformException', () {
    test('a raw c2.d status 10 still explains the OAuth client', () {
      // This is what the login screen used to print verbatim, because the
      // exception type was not a PlatformException and fell into its
      // generic `catch (e)` branch.
      final text = GoogleAuthService.describeRawFailure('c2.d: 10: ');

      expect(text, contains('DEVELOPER_ERROR'));
      expect(text, contains(GoogleAuthService.androidPackageName));
      expect(text, contains(GoogleAuthService.debugSigningSha1));
      expect(text, isNot(contains('c2.d')));
    });

    test('a raw PlatformException toString is recognised', () {
      final text = GoogleAuthService.describeRawFailure(
          'PlatformException(sign_in_failed, c2.d: 10: , null, null)');

      expect(text, contains('DEVELOPER_ERROR'));
    });

    test('the unobfuscated class name is recognised', () {
      expect(
        GoogleAuthService.isDeveloperErrorText(
            'com.google.android.gms.common.api.ApiException: 10: '),
        isTrue,
      );
    });

    test('other status numbers in raw text are not claimed', () {
      for (final raw in <String>[
        'c2.d: 110: ',
        'error: 210: ',
        'c2.d: 8: ',
      ]) {
        expect(GoogleAuthService.isDeveloperErrorText(raw), isFalse,
            reason: raw);
      }
    });

    test('unrelated text keeps the old fallback wording', () {
      expect(
        GoogleAuthService.describeRawFailure('boom'),
        'Google sign-in failed: boom',
      );
    });
  });
}

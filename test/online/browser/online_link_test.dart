import 'package:aurora/online/browser/online_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a signup link confirms the email and removes the tokens', () {
    final IncomingAddress address = readIncomingAddress(
      '#access_token=one&refresh_token=two&expires_in=3600&type=signup',
    );
    expect(address.link.kind, IncomingLinkKind.emailConfirmed);
    expect(address.link.accessToken, 'one');
    expect(address.link.refreshToken, 'two');
    expect(address.link.expiresInSeconds, 3600);
    expect(address.hash, '');
  });

  test('a recovery link asks for a new password', () {
    final IncomingAddress address = readIncomingAddress(
      '#access_token=one&refresh_token=two&expires_in=3600&type=recovery',
    );
    expect(address.link.kind, IncomingLinkKind.recovery);
    expect(address.hash, '');
  });

  test('an expired one time link is too old', () {
    final IncomingAddress address = readIncomingAddress(
      '#error=access_denied&error_code=otp_expired'
      '&error_description=Email+link+is+invalid+or+has+expired',
    );
    expect(address.link.kind, IncomingLinkKind.tooOld);
    expect(address.hash, '');
  });

  test('any error in the link is too old', () {
    final IncomingAddress address = readIncomingAddress(
      '#error=server_error&error_description=Something+went+wrong',
    );
    expect(address.link.kind, IncomingLinkKind.tooOld);
    expect(address.hash, '');
  });

  test('a link on a route keeps the route and removes the parameters', () {
    final IncomingAddress address = readIncomingAddress(
      '#/money?access_token=one&refresh_token=two&type=signup',
    );
    expect(address.link.kind, IncomingLinkKind.emailConfirmed);
    expect(address.hash, '#/money');
  });

  test('a plain route is left alone', () {
    final IncomingAddress address = readIncomingAddress('#/money');
    expect(address.link.kind, IncomingLinkKind.none);
    expect(address.hash, '#/money');
  });

  test('a route with an ordinary query is left alone', () {
    final IncomingAddress address = readIncomingAddress('#/today?x=1');
    expect(address.link.kind, IncomingLinkKind.none);
    expect(address.hash, '#/today?x=1');
  });

  test('no hash is no link', () {
    final IncomingAddress address = readIncomingAddress('');
    expect(address.link.kind, IncomingLinkKind.none);
    expect(address.hash, '');
  });
}

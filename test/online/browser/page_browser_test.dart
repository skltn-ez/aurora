import 'package:aurora/online/core/api.dart';
import 'package:aurora/online/browser/memory_browser_vault.dart';
import 'package:aurora/online/browser/online_link.dart';
import 'package:aurora/online/browser/page_online_browser.dart';
import 'package:aurora/online/browser/tab_lock.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/web_app/session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/sync_helpers.dart';
import 'support.dart';

void main() {
  test('sign in, passphrase and open over the fake server', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser browser = makeBrowser(rig);
    expect(browser.state.gate, OnlineGate.opening);

    await browser.start();
    await waitForGate(browser, OnlineGate.signIn);

    await expectLater(
      browser.signIn(rig.email, 'wrong password'),
      throwsA(
        isA<OnlineException>().having(
          (OnlineException e) => e.problem,
          'problem',
          OnlineProblem.wrongLogin,
        ),
      ),
    );
    await browser.signIn(rig.email, rig.password);
    await waitForGate(browser, OnlineGate.passphrase);

    await expectLater(
      browser.unlock('not the passphrase', stay: false),
      throwsA(
        isA<OnlineException>().having(
          (OnlineException e) => e.problem,
          'problem',
          OnlineProblem.wrongPassphrase,
        ),
      ),
    );
    expect(browser.state.gate, OnlineGate.passphrase);

    await browser.unlock(rig.passphrase, stay: false);
    await waitForGate(browser, OnlineGate.open);
    await waitForSynced(browser);

    final BrowserSession session = browser.buildSession()!;
    expect(await taskTitles(session), <String>['Buy milk']);
    await session.close();
    browser.dispose();
  });

  test('stay unlocked opens at once from kept rows, even offline', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser first = await firstVisit(rig, stay: true);
    final BrowserSession session = first.buildSession()!;
    expect(await taskTitles(session), <String>['Buy milk']);
    await session.close();
    first.dispose();

    final PageOnlineBrowser second = makeBrowser(rig);
    rig.clients.last.offline = true;
    await second.start();
    await waitForGate(second, OnlineGate.open);

    final BrowserSession again = second.buildSession()!;
    expect(await taskTitles(again), <String>['Buy milk']);
    await again.close();
    second.dispose();
  });

  test('without stay, a second visit asks for the passphrase', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser first = await firstVisit(rig, stay: false);
    await first.buildSession()!.close();
    first.dispose();

    final PageOnlineBrowser second = makeBrowser(rig);
    await second.start();
    await waitForGate(second, OnlineGate.passphrase);
    expect(second.state.gate, OnlineGate.passphrase);
    second.dispose();
  });

  test('a second visit pulls only what is new', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser first = await firstVisit(rig, stay: true);
    await first.buildSession()!.close();
    first.dispose();

    await addTask(rig.phone.db, 'task-2', 'Walk dog');
    await rig.phone.syncNow();

    final PageOnlineBrowser second = makeBrowser(rig);
    await second.start();
    await waitForGate(second, OnlineGate.open);
    await waitForSynced(second);

    final List<int> afters = rig.clients.last
        .pullAfters()
        .map((String value) => int.parse(value))
        .toList();
    expect(afters, isNotEmpty);
    expect(afters.first, greaterThan(0));

    final BrowserSession session = second.buildSession()!;
    expect(await taskTitles(session), <String>['Buy milk', 'Walk dog']);
    await session.close();
    second.dispose();
  });

  test('waiting changes survive a reload while offline', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser first = await firstVisit(rig, stay: true);
    final BrowserSession session = first.buildSession()!;
    rig.clients.first.offline = true;
    await setTaskTitle(session.db, 'task-1', 'Buy oat milk');
    await first.syncNow();
    await waitUntil(() => first.state.sync.stage == OnlineStage.waiting);
    await waitUntil(() => rig.vault.waitingCount > 0);
    await session.close();
    first.dispose();

    final PageOnlineBrowser second = makeBrowser(rig);
    rig.clients.last.offline = true;
    await second.start();
    await waitForGate(second, OnlineGate.open);

    final BrowserSession reloaded = second.buildSession()!;
    expect(await taskTitles(reloaded), <String>['Buy oat milk']);

    rig.clients.last.offline = false;
    await second.syncNow();
    await rig.phone.syncNow();
    expect(await taskTitle(rig.phone.db, 'task-1'), 'Buy oat milk');
    await reloaded.close();
    second.dispose();
  });

  test(
    'a changed epoch forgets the copy and asks for the passphrase',
    () async {
      final BrowserRig rig = await makeRig();
      final PageOnlineBrowser first = await firstVisit(rig, stay: true);
      await first.buildSession()!.close();
      first.dispose();

      await rig.phone.sync!.changePassphrase(
        'a brand new passphrase',
        onProgress: (_) {},
      );
      rig.phone.passphrase = 'a brand new passphrase';

      final PageOnlineBrowser second = makeBrowser(rig);
      await second.start();
      await waitForGate(second, OnlineGate.passphrase);
      expect(rig.vault.rowCount, 0);
      expect((await rig.vault.readSnapshot()).hasStayKey, isFalse);

      await second.unlock(rig.passphrase, stay: false);
      await waitForGate(second, OnlineGate.open);
      final BrowserSession session = second.buildSession()!;
      expect(await taskTitles(session), <String>['Buy milk']);
      await session.close();
      second.dispose();
    },
  );

  test(
    'removed from the phone clears the vault and gates signed out',
    () async {
      final BrowserRig rig = await makeRig();
      final PageOnlineBrowser browser = await firstVisit(rig, stay: true);

      final String browserSession = rig.server.sessions.values
          .firstWhere((s) => s.kind == 'browser' && s.registered)
          .id;
      rig.server.removeSession(browserSession);

      await browser.syncNow();
      await waitForGate(browser, OnlineGate.signedOut);
      expect((await rig.vault.readSnapshot()).tokens, isNull);
      expect(rig.vault.rowCount, 0);

      browser.toSignIn();
      await waitForGate(browser, OnlineGate.signIn);
      browser.dispose();
    },
  );

  test('sign out clears the vault and still finishes offline', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser browser = await firstVisit(rig, stay: true);
    rig.clients.first.offline = true;
    await browser.signOut();
    await waitForGate(browser, OnlineGate.signIn);
    expect(await rig.vault.read(), isNull);
    expect(rig.vault.rowCount, 0);
    browser.dispose();
  });

  test('nothing readable is kept in the vault', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser browser = await firstVisit(rig, stay: true);
    final MemoryBrowserVault vault = rig.vault;
    expect(vault.rowCount, greaterThan(0));
    for (final String value in vault.storedText) {
      expect(value.contains('Buy milk'), isFalse);
      expect(value.contains('Buy%20milk'), isFalse);
    }
    expect(vault.storedText.join(' ').contains('Buy milk'), isFalse);
    await browser.buildSession()!.close();
    browser.dispose();
  });

  test('a second tab waits and can take over', () async {
    final BrowserRig rig = await makeRig();
    final MemoryTabLock lock = MemoryTabLock();
    final PageOnlineBrowser first = await firstVisit(
      rig,
      stay: true,
      tabLock: lock,
    );
    await first.buildSession()!.close();

    final PageOnlineBrowser second = makeBrowser(rig, tabLock: lock);
    await second.start();
    expect(second.heldByAnotherTab, isTrue);
    await waitForGate(second, OnlineGate.signIn);

    await second.useHere();
    expect(second.heldByAnotherTab, isFalse);
    await waitForGate(second, OnlineGate.open);
    await waitUntil(() => first.heldByAnotherTab);

    final BrowserSession session = second.buildSession()!;
    expect(await taskTitles(session), <String>['Buy milk']);
    await session.close();
    second.dispose();
    first.dispose();
  });

  test(
    'email confirmation link shows the message and drops the tokens',
    () async {
      final BrowserRig rig = await makeRig();
      final OnlineTokens phoneTokens = rig.phone.tokens.value!;
      final PageOnlineBrowser browser = makeBrowser(
        rig,
        link: IncomingLink(
          IncomingLinkKind.emailConfirmed,
          accessToken: phoneTokens.accessToken,
          refreshToken: phoneTokens.refreshToken,
          expiresInSeconds: 3600,
        ),
      );
      await browser.start();
      await waitForGate(browser, OnlineGate.emailConfirmed);
      expect(await rig.vault.read(), isNull);
      await waitUntil(
        () => !rig.server.accessTokens.containsKey(phoneTokens.accessToken),
      );
      browser.dispose();
    },
  );

  test('recovery link sets a new password and then signs in', () async {
    final BrowserRig rig = await makeRig();
    final OnlineTokens phoneTokens = rig.phone.tokens.value!;
    final PageOnlineBrowser browser = makeBrowser(
      rig,
      link: IncomingLink(
        IncomingLinkKind.recovery,
        accessToken: phoneTokens.accessToken,
        refreshToken: phoneTokens.refreshToken,
        expiresInSeconds: 3600,
      ),
    );
    await browser.start();
    await waitForGate(browser, OnlineGate.newPassword);
    expect(await rig.vault.read(), isNull);

    await browser.setPassword('new password 24');
    await waitForGate(browser, OnlineGate.signIn);
    expect(await rig.vault.read(), isNull);

    await browser.signIn(rig.email, 'new password 24');
    await waitForGate(browser, OnlineGate.passphrase);
    await browser.unlock(rig.passphrase, stay: false);
    await waitForGate(browser, OnlineGate.open);
    final BrowserSession session = browser.buildSession()!;
    expect(await taskTitles(session), <String>['Buy milk']);
    await session.close();
    browser.dispose();
  });

  test('an expired link shows the too old page', () async {
    final BrowserRig rig = await makeRig();
    final PageOnlineBrowser browser = makeBrowser(
      rig,
      link: const IncomingLink(IncomingLinkKind.tooOld),
    );
    await browser.start();
    await waitForGate(browser, OnlineGate.linkTooOld);
    browser.toSignIn();
    await waitForGate(browser, OnlineGate.signIn);
    browser.dispose();
  });
}

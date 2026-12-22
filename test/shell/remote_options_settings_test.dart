import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/ui/settings/keys_pane.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test(
    'the agent settings are read again each time they are asked for',
    () async {
      final Env data = shellEnvData();
      addTearDown(data.close);
      final SettingsRepository settings = SettingsRepository(data.db, data.ctx);

      // Nothing chosen yet: Built in, so no service is called.
      expect((await remoteOptionsFrom(settings)).builtIn, isTrue);

      await settings.setString(kPreferredAgentSetting, 'gemini');
      RemoteOptions o = await remoteOptionsFrom(settings);
      expect(o.builtIn, isFalse);
      expect(o.preferred, AiService.gemini);

      await settings.setString(kPreferredAgentSetting, 'builtin');
      expect((await remoteOptionsFrom(settings)).builtIn, isTrue);

      await settings.setString(SettingKeys.answerQuality, 'high');
      await settings.setBool(SettingKeys.keyFallback, false);
      o = await remoteOptionsFrom(settings);
      expect(o.keyFallback, isFalse);
      expect(o.quality, AnswerQuality.high);
    },
  );
}

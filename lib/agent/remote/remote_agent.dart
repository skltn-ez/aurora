/// The remote AI agent: the user's own key, sent straight to Claude, OpenAI or
/// Gemini. No server. Falls back to the built-in parser when it cannot answer.
library;

export 'src/ai_common.dart';
export 'src/key_vault.dart';
export 'src/output_parsing.dart'
    show
        parseUnderstanding,
        parseFoodPhoto,
        parseReceiptPhoto,
        understandPrompt,
        understandSchema,
        secretKindIn;
export 'src/photo_prep.dart';
export 'src/providers.dart';
export 'src/remote_agent.dart';
export 'src/transport.dart';

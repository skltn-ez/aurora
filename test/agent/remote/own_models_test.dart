import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(Object body) =>
    Uint8List.fromList(utf8.encode(jsonEncode(body)));

void main() {
  group('reading model lists', () {
    test('reads data, models and top-level list shapes', () {
      final List<OwnModel> fromData = parseOwnModels(
        _bytes(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'id': 'a',
              'input_modalities': <Object?>['text'],
            },
            <String, Object?>{'id': 'b'},
          ],
        }),
      )!;
      expect(fromData.map((OwnModel m) => m.id), <String>['a', 'b']);
      expect(fromData[0].kind, OwnModelKind.answers);
      expect(fromData[1].kind, OwnModelKind.unknown);

      final List<OwnModel> fromModels = parseOwnModels(
        _bytes(<String, Object?>{
          'models': <Object?>[
            <String, Object?>{'name': 'models/foo'},
          ],
        }),
      )!;
      expect(fromModels.single.id, 'models/foo');

      final List<OwnModel> fromList = parseOwnModels(
        _bytes(<Object?>[
          <String, Object?>{'id': 'whisper-1'},
        ]),
      )!;
      expect(fromList.single.kind, OwnModelKind.hears);

      expect(parseOwnModels(_bytes(<Object?>[])), isEmpty);
    });

    test('trims ids and skips blank or duplicate entries', () {
      final List<OwnModel> models = parseOwnModels(
        _bytes(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{'id': '  m1  '},
            <String, Object?>{'id': 'm1'},
            <String, Object?>{'id': '   '},
            <String, Object?>{'name': 5},
            'not a map',
          ],
        }),
      )!;
      expect(models.map((OwnModel m) => m.id), <String>['m1']);
    });

    test('bad JSON or unrecognized shapes return null', () {
      expect(
        parseOwnModels(Uint8List.fromList(utf8.encode('{not json'))),
        isNull,
      );
      expect(parseOwnModels(_bytes(<String, Object?>{})), isNull);
      expect(parseOwnModels(_bytes(<String, Object?>{'data': 'no'})), isNull);
      expect(parseOwnModels(_bytes(42)), isNull);
    });
  });

  group('model kinds', () {
    test('metadata decides the kind and hides non-chat models', () {
      final List<OwnModel> models = parseOwnModels(
        _bytes(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'id': 'text-chat',
              'input_modalities': <Object?>['text'],
            },
            <String, Object?>{
              'id': 'vision-meta',
              'architecture': <String, Object?>{
                'input_modalities': <Object?>['text', 'image'],
                'output_modalities': <Object?>['text'],
              },
            },
            <String, Object?>{
              'id': 'hear-meta',
              'input_modalities': <Object?>['audio'],
            },
            <String, Object?>{
              'id': 'speak-meta',
              'output_modalities': <Object?>['audio'],
            },
            <String, Object?>{
              'id': 'audio-chat',
              'input_modalities': <Object?>['text', 'audio'],
              'output_modalities': <Object?>['text'],
            },
            <String, Object?>{
              'id': 'embed-meta',
              'output_modalities': <Object?>['embedding'],
            },
            <String, Object?>{
              'id': 'image-meta',
              'output_modalities': <Object?>['image'],
            },
          ],
        }),
      )!;
      expect(
        models.map((OwnModel m) => (m.id, m.kind)),
        <(String, OwnModelKind)>[
          ('text-chat', OwnModelKind.answers),
          ('vision-meta', OwnModelKind.answersAndPhotos),
          ('hear-meta', OwnModelKind.hears),
          ('speak-meta', OwnModelKind.speaks),
          ('audio-chat', OwnModelKind.answers),
        ],
      );
    });

    test('modality strings and capabilities are understood', () {
      final List<OwnModel> models = parseOwnModels(
        _bytes(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'id': 'modality-vision',
              'modality': 'text+image->text',
            },
            <String, Object?>{
              'id': 'modality-speak',
              'modality': 'text->audio',
            },
            <String, Object?>{'id': 'modality-hear', 'modality': 'audio->text'},
            <String, Object?>{
              'id': 'vision-cap-map',
              'capabilities': <String, Object?>{'vision': true},
            },
            <String, Object?>{
              'id': 'vision-cap-list',
              'capabilities': <Object?>['vision'],
            },
          ],
        }),
      )!;
      expect(models.map((OwnModel m) => m.kind), <OwnModelKind>[
        OwnModelKind.answersAndPhotos,
        OwnModelKind.speaks,
        OwnModelKind.hears,
        OwnModelKind.answersAndPhotos,
        OwnModelKind.answersAndPhotos,
      ]);
    });

    test('well-known names classify and gen/embedding models are omitted', () {
      final List<OwnModel> models = parseOwnModels(
        _bytes(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{'id': 'whisper-1'},
            <String, Object?>{'id': 'my-tts-model'},
            <String, Object?>{'id': 'mystery-model'},
            <String, Object?>{'id': 'text-embedding-3-small'},
            <String, Object?>{'id': 'embed-1'},
            <String, Object?>{'id': 'moderation'},
            <String, Object?>{'id': 'dall-e-3'},
            <String, Object?>{'id': 'gpt-image-1'},
          ],
        }),
      )!;
      expect(
        models.map((OwnModel m) => (m.id, m.kind)),
        <(String, OwnModelKind)>[
          ('whisper-1', OwnModelKind.hears),
          ('my-tts-model', OwnModelKind.speaks),
          ('mystery-model', OwnModelKind.unknown),
        ],
      );
      expect(
        classifyOwnModel('x', <String, Object?>{
          'capabilities': <String, Object?>{'vision': true},
        }),
        OwnModelKind.answersAndPhotos,
      );
    });

    test('OwnModel json round trip and equality', () {
      const OwnModel model = OwnModel(id: 'm', kind: OwnModelKind.hears);
      expect(OwnModel.fromJson(model.toJson()), model);
      expect(OwnModel.fromJson(<String, Object?>{'id': 'm'}), isNull);
      expect(
        OwnModel.fromJson(<String, Object?>{'id': 'm', 'kind': 'bad'}),
        isNull,
      );
      expect(OwnModel.fromJson('bad'), isNull);
    });
  });
}

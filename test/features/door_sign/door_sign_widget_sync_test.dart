import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/door_sign.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/door_sign_painter.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/home_widget/door_sign_widget_contract.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/home_widget/door_sign_widget_sync.dart';

import 'fake_home_widget_storage.dart';

void main() {
  final tree = DoorSign.byId('tree')!;
  final gifts = DoorSign.byId('gifts')!;

  group('DoorSignWidgetState', () {
    test('round-trips through JSON', () {
      final state = DoorSignWidgetState(
        signId: 'tree',
        title: 'Decorating the tree',
        images: {'square': 'door_sign_tree_square'},
        updatedAt: DateTime.fromMillisecondsSinceEpoch(1767225600000),
      );
      final decoded = DoorSignWidgetState.fromJson(
        jsonDecode(jsonEncode(state.toJson())),
      );
      expect(decoded?.signId, 'tree');
      expect(decoded?.images, {'square': 'door_sign_tree_square'});
      expect(decoded?.updatedAt, state.updatedAt);
    });

    test('treats an unknown version as missing', () {
      final json = {
        'version': 2,
        'sign': {
          'id': 'tree',
          'title': 'x',
          'images': {'square': 'door_sign_tree_square'},
          'updatedAt': 0,
        },
      };
      expect(DoorSignWidgetState.fromJson(json), isNull);
    });
  });

  group('DoorSignWidgetSync', () {
    test('writes a PNG per shape and the state, then redraws', () async {
      final storage = FakeHomeWidgetStorage();
      final sync = DoorSignWidgetSync(
        storage: storage,
        render: (_, shape, _) async => Uint8List.fromList([shape.index]),
        writeLayers: false,
      );

      await sync.hang(tree);

      expect(storage.pngs, {
        'door_sign_tree_square': [0],
        'door_sign_tree_wide': [1],
        'door_sign_tree_tall': [2],
      });
      final state = DoorSignWidgetState.fromJson(
        jsonDecode(storage.strings[DoorSignWidgetContract.stateKey]!),
      );
      expect(state?.images, {
        'square': 'door_sign_tree_square',
        'wide': 'door_sign_tree_wide',
        'tall': 'door_sign_tree_tall',
      });
      expect(storage.refreshes, 1);
      expect(await sync.current(), tree);
      expect(state?.layers, isNull);
    });

    test('also writes the layers for the animated Android widget', () async {
      final storage = FakeHomeWidgetStorage();
      final sync = DoorSignWidgetSync(
        storage: storage,
        render: (_, shape, layer) async =>
            Uint8List.fromList([layer.index, shape.index]),
        writeLayers: true,
      );

      await sync.hang(tree);

      expect(storage.pngs, {
        'door_sign_tree_square': [0, 0],
        'door_sign_tree_wide': [0, 1],
        'door_sign_tree_tall': [0, 2],
        'door_sign_scene_square': [1, 0],
        'door_sign_scene_wide': [1, 1],
        'door_sign_scene_tall': [1, 2],
        'door_sign_snow': [2, 0],
        'door_sign_tree_board': [3, 0],
      });
      final layers = DoorSignWidgetState.fromJson(
        jsonDecode(storage.strings[DoorSignWidgetContract.stateKey]!),
      )?.layers;
      expect(layers?.scene, {
        'square': 'door_sign_scene_square',
        'wide': 'door_sign_scene_wide',
        'tall': 'door_sign_scene_tall',
      });
      expect(layers?.snow, 'door_sign_snow');
      expect(layers?.board, 'door_sign_tree_board');
    });

    test(
      'keeps the last tapped sign when renders finish out of order',
      () async {
        final storage = FakeHomeWidgetStorage();
        final slowTree = Completer<Uint8List>();
        final sync = DoorSignWidgetSync(
          storage: storage,
          render: (sign, _, _) =>
              sign == tree ? slowTree.future : Future.value(Uint8List(0)),
        );

        final first = sync.hang(tree);
        final second = sync.hang(gifts);
        slowTree.complete(Uint8List(0));
        await Future.wait([first, second]);

        expect(await sync.current(), gifts);
      },
    );

    test('a failed write does not block the next one', () async {
      final storage = FakeHomeWidgetStorage();
      final sync = DoorSignWidgetSync(
        storage: storage,
        render: (sign, _, _) => sign == tree
            ? Future.error(StateError('render failed'))
            : Future.value(Uint8List(0)),
      );

      await expectLater(sync.hang(tree), throwsStateError);
      await sync.hang(gifts);

      expect(await sync.current(), gifts);
    });

    test('maps widget taps to signs', () async {
      final storage = FakeHomeWidgetStorage();
      final sync = DoorSignWidgetSync(storage: storage);
      final taps = sync.taps().first;

      storage.tapController.add(
        Uri.parse('doorsign://sign?homeWidget&id=gifts'),
      );

      expect(await taps, gifts);
    });
  });

  for (final (shape, width, height) in [
    (DoorSignShape.square, 900, 900),
    (DoorSignShape.wide, 1800, 900),
    (DoorSignShape.tall, 900, 1800),
  ]) {
    test('renders a ${shape.name} PNG at 3x of the design size', () async {
      final bytes = await renderDoorSignPng(tree, shape);
      // PNG signature, then the IHDR width and height.
      expect(bytes.sublist(1, 4), utf8.encode('PNG'));
      final header = ByteData.sublistView(bytes, 16, 24);
      expect(header.getUint32(0), width);
      expect(header.getUint32(4), height);
    });
  }
}

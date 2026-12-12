import 'dart:async';

import 'package:flutter/material.dart';

import 'door_sign.dart';
import 'door_sign_painter.dart';
import 'home_widget/door_sign_widget_sync.dart';

/// Picks the sign that hangs on the home screen.
class DoorSignScreen extends StatefulWidget {
  const DoorSignScreen({super.key, required this.sync});

  final DoorSignWidgetSync sync;

  @override
  State<DoorSignScreen> createState() => _DoorSignScreenState();
}

class _DoorSignScreenState extends State<DoorSignScreen> {
  DoorSign _sign = DoorSign.all.first;
  StreamSubscription<DoorSign>? _taps;

  /// Set once a sign is chosen in the app or on the widget, so a slow
  /// [_restore] can't put the old sign back over it.
  bool _chosen = false;

  @override
  void initState() {
    super.initState();
    _restore();
    _taps = widget.sync.taps().listen(_openedFromWidget);
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    final current = await widget.sync.current();
    if (!mounted || _chosen) return;
    if (current == null) {
      // First launch: put the default sign on the widget right away.
      await _hang(_sign);
    } else {
      setState(() => _sign = current);
    }
  }

  Future<void> _hang(DoorSign sign) async {
    setState(() {
      _chosen = true;
      _sign = sign;
    });
    try {
      await widget.sync.hang(sign);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't update the widget")),
      );
    }
  }

  /// The widget already shows [sign], so the app only follows it: the
  /// preview and the list select it, and nothing is written back.
  void _openedFromWidget(DoorSign sign) {
    if (!mounted) return;
    setState(() {
      _chosen = true;
      _sign = sign;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Door sign')),
      body: ListView(
        padding: const .all(16),
        children: [
          _SignPreview(sign: _sign),
          const SizedBox(height: 24),
          Text(
            'Hang a sign on your home screen',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final sign in DoorSign.all)
            _SignTile(
              sign: sign,
              selected: sign.id == _sign.id,
              onTap: () => _hang(sign),
            ),
        ],
      ),
    );
  }
}

/// The same painter the widget image is rendered with.
class _SignPreview extends StatelessWidget {
  const _SignPreview({required this.sign});

  final DoorSign sign;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox.square(
        dimension: 240,
        child: ClipRRect(
          borderRadius: .circular(28),
          child: CustomPaint(painter: DoorSignPainter(sign)),
        ),
      ),
    );
  }
}

class _SignTile extends StatelessWidget {
  const _SignTile({
    required this.sign,
    required this.selected,
    required this.onTap,
  });

  final DoorSign sign;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Text(
        sign.emoji,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      title: Text(sign.title),
      trailing: selected ? const Icon(Icons.check) : null,
      selected: selected,
      onTap: onTap,
    );
  }
}

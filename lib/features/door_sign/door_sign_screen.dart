import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'door_sign.dart';
import 'door_sign_painter.dart';
import 'home_widget/door_sign_home_screen.dart';
import 'home_widget/door_sign_widget_sync.dart';

/// Picks the sign that hangs on the home screen.
class DoorSignScreen extends StatefulWidget {
  const DoorSignScreen({
    super.key,
    required this.sync,
    this.homeScreen = const DoorSignHomeScreen(),
  });

  final DoorSignWidgetSync sync;
  final DoorSignHomeScreen homeScreen;

  @override
  State<DoorSignScreen> createState() => _DoorSignScreenState();
}

class _DoorSignScreenState extends State<DoorSignScreen> {
  DoorSign _sign = DoorSign.all.first;
  HomeScreenStatus? _homeScreen;
  StreamSubscription<DoorSign>? _taps;
  late final AppLifecycleListener _lifecycle;

  /// Set once a sign is chosen in the app or on the widget, so a slow
  /// [_restore] can't put the old sign back over it.
  bool _chosen = false;

  @override
  void initState() {
    super.initState();
    _restore();
    _refreshHomeScreen();
    // The user adds the widget outside the app, so check again on every return.
    _lifecycle = AppLifecycleListener(onResume: _refreshHomeScreen);
    _taps = widget.sync.taps().listen(_openedFromWidget);
  }

  @override
  void dispose() {
    _taps?.cancel();
    _lifecycle.dispose();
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

  Future<void> _refreshHomeScreen() async {
    final status = await widget.homeScreen.status();
    if (!mounted) return;
    setState(() => _homeScreen = status);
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
    final homeScreen = _homeScreen;
    return Scaffold(
      appBar: AppBar(title: const Text('Door sign')),
      body: ListView(
        padding: const .all(16),
        children: [
          _SignPreview(sign: _sign),
          if (homeScreen != null) ...[
            const SizedBox(height: 16),
            _HomeScreenRow(
              status: homeScreen,
              onAdd: widget.homeScreen.requestPin,
            ),
          ],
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

/// The same painter the widget image is rendered with, set in motion: snow
/// falls, and a newly hung sign swings on its nail. The widget PNG is the
/// still frame, with both at zero.
class _SignPreview extends StatefulWidget {
  const _SignPreview({required this.sign});

  final DoorSign sign;

  @override
  State<_SignPreview> createState() => _SignPreviewState();
}

class _SignPreviewState extends State<_SignPreview>
    with TickerProviderStateMixin {
  // A lightly damped spring: the board swings a few times, then hangs still.
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 30,
    ratio: 0.15,
  );

  late final _swing = AnimationController.unbounded(vsync: this);
  late final _snowfall = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late final _motion = Listenable.merge([_swing, _snowfall]);

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion) {
      _snowfall.stop();
    } else if (!_snowfall.isAnimating) {
      _snowfall.repeat();
    }
  }

  @override
  void didUpdateWidget(_SignPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sign.id != widget.sign.id && !_reduceMotion) {
      // Hung slightly tilted, the board swings back to rest.
      _swing.animateWith(SpringSimulation(_spring, 0.3, 0, 0));
    }
  }

  @override
  void dispose() {
    _swing.dispose();
    _snowfall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox.square(
        dimension: 240,
        child: ClipRRect(
          borderRadius: .circular(28),
          child: ListenableBuilder(
            listenable: _motion,
            builder: (context, _) => CustomPaint(
              painter: DoorSignPainter(
                widget.sign,
                swing: _swing.value,
                snowfall: _snowfall.value,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Whether the widget is on the home screen, from our own method channel.
class _HomeScreenRow extends StatelessWidget {
  const _HomeScreenRow({required this.status, required this.onAdd});

  final HomeScreenStatus status;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    if (status.pinned) {
      return const ListTile(
        leading: Icon(Icons.check_circle_outline),
        title: Text('Hanging on your home screen'),
      );
    }
    if (status.canRequestPin) {
      return Center(
        child: FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_to_home_screen),
          label: const Text('Add to home screen'),
        ),
      );
    }
    return const ListTile(
      leading: Icon(Icons.touch_app_outlined),
      title: Text('Long-press your home screen and add the Door sign widget'),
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

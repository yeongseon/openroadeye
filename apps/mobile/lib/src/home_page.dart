import 'package:material_ui/material_ui.dart';

import 'camera/camera_gateway.dart';
import 'replay/replay_engine.dart';
import 'session_controller.dart';

class HomePage extends StatefulWidget {
  const HomePage({required this.controller, super.key});

  final SessionController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` also fires while the system permission dialog is shown, so
    // only a real pause or detach ends the session.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      widget.controller.onBackgrounded();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(flex: 3, child: _PreviewArea(controller: c)),
                _StatusBar(controller: c),
                _Actions(controller: c),
                Expanded(flex: 2, child: _CandidateList(controller: c)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PreviewArea extends StatelessWidget {
  const _PreviewArea({required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: controller.phase == Phase.initializing
            ? const CircularProgressIndicator(key: Key('initializing'))
            : controller.showPreview
            ? KeyedSubtree(
                key: const Key('preview'),
                child: controller.camera.buildPreview(context),
              )
            : Icon(
                Icons.videocam_off_outlined,
                key: const Key('no-preview'),
                color: scheme.outline,
                size: 48,
              ),
      ),
    );
  }
}

String _statusLabel(SessionController c) {
  switch (c.phase) {
    case Phase.initializing:
      return 'Initializing';
    case Phase.idle:
      return 'Ready';
    case Phase.starting:
      return 'Starting';
    case Phase.running:
      return 'Running';
    case Phase.stopping:
      return 'Stopping';
    case Phase.unsupported:
      return 'Camera unsupported on this platform';
    case Phase.error:
      return c.failure == Failure.permissionDenied
          ? 'Camera permission denied'
          : 'Camera error';
  }
}

String _diagnosticsLabel(CameraDiagnostics d) =>
    'Frames ${d.analyzedFrames} · ${d.width}×${d.height}';

String _ms(double? v) => v == null ? 'n/a' : v.toStringAsFixed(2);

/// Second diagnostics line. Unavailable values render `n/a`, never zero.
/// "Callback" is only the native analyzer callback body, not end-to-end or
/// model latency. Drops are not observable through CameraX, so always `n/a`.
String analyzerStatsLabel(CameraDiagnostics d) {
  final fps = d.analysisFps == null ? 'n/a' : d.analysisFps!.toStringAsFixed(1);
  return 'Analyzer $fps/s · callback ms last ${_ms(d.callbackLastMs)} '
      'mean ${_ms(d.callbackMeanMs)} max ${_ms(d.callbackMaxMs)} '
      'p50 ${_ms(d.callbackP50Ms)} p95 ${_ms(d.callbackP95Ms)} '
      '(n=${d.latencySamples}) · dropped n/a';
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final isError = c.phase == Phase.error || c.phase == Phase.unsupported;
    final color = isError ? Theme.of(context).colorScheme.error : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Text(
            _statusLabel(c),
            key: const Key('status'),
            style: TextStyle(color: color),
          ),
          const SizedBox(width: 8),
          if (c.phase == Phase.running)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _diagnosticsLabel(c.diagnostics),
                    key: const Key('diagnostics'),
                  ),
                  Text(
                    analyzerStatsLabel(c.diagnostics),
                    key: const Key('analyzer-stats'),
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: FilledButton(
              key: const Key('start-stop'),
              onPressed: c.canStop
                  ? c.stop
                  : c.canStart
                  ? c.start
                  : null,
              child: Text(c.canStop ? 'Stop' : 'Start'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              key: const Key('replay'),
              onPressed: c.canReplay ? c.runReplay : null,
              child: const Text('Replay'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidateList extends StatelessWidget {
  const _CandidateList({required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c.bridgeFailed || c.replayFailed) {
      return Center(
        child: Text(
          'Replay unavailable',
          key: const Key('replay-error'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      );
    }
    return ListView.builder(
      key: const Key('candidates'),
      itemCount: c.candidates.length,
      itemBuilder: (context, i) => _CandidateTile(candidate: c.candidates[i]),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({required this.candidate});

  final Candidate candidate;

  @override
  Widget build(BuildContext context) {
    final direction = candidate.direction == CandidateDirection.leftToRight
        ? 'Left to right'
        : 'Right to left';
    final start = (candidate.startMs / 1000).toStringAsFixed(1);
    final end = (candidate.endMs / 1000).toStringAsFixed(1);
    return ListTile(
      dense: true,
      leading: Icon(
        candidate.direction == CandidateDirection.leftToRight
            ? Icons.arrow_forward
            : Icons.arrow_back,
      ),
      title: Text(direction),
      subtitle: Text('Synthetic candidate · $start–$end s'),
    );
  }
}

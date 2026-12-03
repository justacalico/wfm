enum DesktopUpdateState {
  preparing,
  downloading,
  verifying,
  ready,
  installing,
  relaunching,
  done,
  error,
  unknown,
}

class DesktopUpdateStatus {
  final DesktopUpdateState state;
  final double? progress;
  final String message, version;
  const DesktopUpdateStatus(
    this.state, {
    this.progress,
    this.message = '',
    this.version = '',
  });

  factory DesktopUpdateStatus.fromJson(Map<String, dynamic> j) {
    final state = switch ('${j['state'] ?? ''}') {
      'preparing' => DesktopUpdateState.preparing,
      'downloading' => DesktopUpdateState.downloading,
      'verifying' => DesktopUpdateState.verifying,
      'ready' => DesktopUpdateState.ready,
      'installing' => DesktopUpdateState.installing,
      'relaunching' => DesktopUpdateState.relaunching,
      'done' => DesktopUpdateState.done,
      'error' => DesktopUpdateState.error,
      _ => DesktopUpdateState.unknown,
    };
    return DesktopUpdateStatus(
      state,
      progress: (j['progress'] as num?)?.toDouble(),
      message: '${j['message'] ?? ''}',
      version: '${j['version'] ?? ''}',
    );
  }
}

class DesktopUpdateSession {
  final Stream<DesktopUpdateStatus> statuses;
  final Object process;
  const DesktopUpdateSession(this.statuses, this.process);
}

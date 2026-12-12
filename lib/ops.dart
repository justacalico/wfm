class OpsQueue {
  final _running = <String>{};

  bool busy(String id) => _running.contains(id);

  Future<T> run<T>(String id, Future<T> Function() work) async {
    _running.add(id);
    try {
      return await work();
    } finally {
      _running.remove(id);
    }
  }
}

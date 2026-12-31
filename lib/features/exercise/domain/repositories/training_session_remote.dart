import '../models/saved_training_session.dart';

abstract interface class TrainingSessionRemote {
  bool get enabled;
  Future<void> submit(SavedTrainingSession session);
  Future<List<SavedTrainingSession>> fetchHistory(String ownerId);
}

class TrainingSessionRejected implements Exception {
  const TrainingSessionRejected();
}

/// The server gave no answer: there is no connection, or it is not reachable.
class TrainingSessionUnreachable implements Exception {
  const TrainingSessionUnreachable();
}

/// The session ends later than the server's clock, because the phone's was
/// ahead. It is valid once [wait] has passed.
class TrainingSessionTooEarly implements Exception {
  final Duration wait;
  const TrainingSessionTooEarly(this.wait);
}

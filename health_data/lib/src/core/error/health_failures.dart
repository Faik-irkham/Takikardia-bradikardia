class HealthFailure implements Exception {
  const HealthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class PermissionDeniedFailure extends HealthFailure {
  const PermissionDeniedFailure(super.message);
}

class DataFetchFailure extends HealthFailure {
  const DataFetchFailure(super.message);
}

class DataNormalizationFailure extends HealthFailure {
  const DataNormalizationFailure(super.message);
}

class HealthConnectUnavailableFailure extends HealthFailure {
  const HealthConnectUnavailableFailure(super.message);
}

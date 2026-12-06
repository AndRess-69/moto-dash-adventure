enum ServiceStatus { idle, connecting, ready, disconnected, unavailable, error }

class ServiceState<T> {
  const ServiceState({required this.status, this.data, this.message});

  final ServiceStatus status;
  final T? data;
  final String? message;

  bool get isReady => status == ServiceStatus.ready;
}

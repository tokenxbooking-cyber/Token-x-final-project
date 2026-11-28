/// 'queue' = Queue-Based providers (Doctor, Salon, Bank, etc.)
/// 'task'  = Task-Based providers (Plumber, Electrician, etc.)
enum ProviderWorkType { queue, task }

enum AvailabilityStatus { available, busy, offline }

enum QueueStatus { waiting, serving, hold, skip, completed }

enum JobStatus { pending, accepted, inProgress, completed, cancelled }

ProviderWorkType providerWorkTypeFromString(String val) {
  return ProviderWorkType.values.firstWhere((e) => e.name == val, orElse: () => ProviderWorkType.queue);
}

AvailabilityStatus availabilityStatusFromString(String val) {
  return AvailabilityStatus.values.firstWhere((e) => e.name == val, orElse: () => AvailabilityStatus.offline);
}

QueueStatus queueStatusFromString(String val) {
  return QueueStatus.values.firstWhere((e) => e.name == val, orElse: () => QueueStatus.waiting);
}

JobStatus jobStatusFromString(String val) {
  return JobStatus.values.firstWhere((e) => e.name == val, orElse: () => JobStatus.pending);
}

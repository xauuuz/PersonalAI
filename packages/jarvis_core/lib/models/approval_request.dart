enum ApprovalStatus { pending, approved, denied }

enum ApprovalKind {
  /// Might spend money, hit a paid API, or create an account.
  sensitiveAction,

  /// Asks Jarvis to modify/update the app itself (self-update pipeline).
  selfUpdate,
}

/// A client-side safety gate: before a message that could trigger a paid
/// action or a self-modifying change is sent onward, the user must approve
/// it here first.
class ApprovalRequest {
  final String id;
  final String message;
  final String reason;
  final DateTime createdAt;
  final ApprovalKind kind;
  ApprovalStatus status;

  ApprovalRequest({
    required this.id,
    required this.message,
    required this.reason,
    required this.createdAt,
    this.kind = ApprovalKind.sensitiveAction,
    this.status = ApprovalStatus.pending,
  });
}

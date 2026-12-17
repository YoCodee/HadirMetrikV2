class TaskSummary {
  final int id;
  final String title;
  final String desc;
  final String priority;
  final String status;
  final bool requiresPhotoProof;
  final int? divisionId;
  final int? createdBy;
  final DateTime? dueAt;
  final DateTime? cancelledAt;
  final DateTime? createdAt;

  TaskSummary({
    required this.id,
    required this.title,
    required this.desc,
    required this.priority,
    required this.status,
    required this.requiresPhotoProof,
    this.divisionId,
    this.createdBy,
    this.dueAt,
    this.cancelledAt,
    this.createdAt,
  });

  factory TaskSummary.fromJson(Map<String, dynamic> json) => TaskSummary(
        id: json['id'] as int? ?? 0,
        title: json['title'] as String? ?? '',
        desc: json['description'] as String? ?? '',
        priority: json['priority'] as String? ?? 'medium',
        status: json['status'] as String? ?? 'active',
        requiresPhotoProof: json['requires_photo_proof'] == true,
        divisionId: json['division_id'] as int?,
        createdBy: json['created_by'] as int?,
        dueAt: json['due_at'] != null ? DateTime.tryParse(json['due_at'].toString()) : null,
        cancelledAt: json['cancelled_at'] != null ? DateTime.tryParse(json['cancelled_at'].toString()) : null,
        createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      );
}

class TaskAssignmentSummary {
  final int id;
  final int taskId;
  final int employeeId;
  final String? employeeName;
  final String status;
  final int progressPercent;
  final List<TaskChecklistEntry> checklist;
  final DateTime? assignedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;

  TaskAssignmentSummary({
    required this.id,
    required this.taskId,
    required this.employeeId,
    this.employeeName,
    required this.status,
    required this.progressPercent,
    required this.checklist,
    this.assignedAt,
    this.startedAt,
    this.completedAt,
  });

  factory TaskAssignmentSummary.fromJson(Map<String, dynamic> json) {
    final rawChecklist = json['checklist'];
    final list = <TaskChecklistEntry>[];
    if (rawChecklist is List) {
      for (final item in rawChecklist) {
        if (item is Map<String, dynamic>) {
          list.add(TaskChecklistEntry.fromJson(item));
        } else if (item is String) {
          list.add(TaskChecklistEntry(label: item, done: false));
        }
      }
    }
    return TaskAssignmentSummary(
      id: json['id'] as int? ?? 0,
      taskId: json['task_id'] as int? ?? 0,
      employeeId: json['employee_id'] as int? ?? 0,
      employeeName: json['employee_name'] as String?,
      status: json['status'] as String? ?? 'assigned',
      progressPercent: json['progress_percent'] as int? ?? 0,
      checklist: list,
      assignedAt: json['assigned_at'] != null ? DateTime.tryParse(json['assigned_at'].toString()) : null,
      startedAt: json['started_at'] != null ? DateTime.tryParse(json['started_at'].toString()) : null,
      completedAt: json['completed_at'] != null ? DateTime.tryParse(json['completed_at'].toString()) : null,
    );
  }
}

class TaskChecklistEntry {
  final String label;
  bool done;

  TaskChecklistEntry({required this.label, this.done = false});

  factory TaskChecklistEntry.fromJson(Map<String, dynamic> json) => TaskChecklistEntry(
        label: json['label'] as String? ?? '',
        done: json['done'] == true,
      );

  Map<String, dynamic> toJson() => {'label': label, 'done': done};
}

class TaskSubmissionSummary {
  final int id;
  final int taskAssignmentId;
  final String? note;
  final List<TaskChecklistEntry> checklist;
  final String reviewStatus;
  final int? reviewRating;
  final String? reviewNote;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;

  TaskSubmissionSummary({
    required this.id,
    required this.taskAssignmentId,
    this.note,
    required this.checklist,
    required this.reviewStatus,
    this.reviewRating,
    this.reviewNote,
    this.submittedAt,
    this.reviewedAt,
  });

  factory TaskSubmissionSummary.fromJson(Map<String, dynamic> json) {
    final rawChecklist = json['checklist'];
    final list = <TaskChecklistEntry>[];
    if (rawChecklist is List) {
      for (final item in rawChecklist) {
        if (item is Map<String, dynamic>) {
          list.add(TaskChecklistEntry.fromJson(item));
        }
      }
    }
    return TaskSubmissionSummary(
      id: json['id'] as int? ?? 0,
      taskAssignmentId: json['task_assignment_id'] as int? ?? 0,
      note: json['note'] as String?,
      checklist: list,
      reviewStatus: json['review_status'] as String? ?? 'pending',
      reviewRating: json['review_rating'] as int?,
      reviewNote: json['review_note'] as String?,
      submittedAt: json['submitted_at'] != null ? DateTime.tryParse(json['submitted_at'].toString()) : null,
      reviewedAt: json['reviewed_at'] != null ? DateTime.tryParse(json['reviewed_at'].toString()) : null,
    );
  }
}

class TaskAttachmentSummary {
  final int id;
  final int? taskSubmissionId;
  final String kind;
  final String originalName;
  final String mimeType;
  final int sizeBytes;
  final DateTime? createdAt;

  TaskAttachmentSummary({
    required this.id,
    this.taskSubmissionId,
    required this.kind,
    required this.originalName,
    required this.mimeType,
    required this.sizeBytes,
    this.createdAt,
  });

  factory TaskAttachmentSummary.fromJson(Map<String, dynamic> json) => TaskAttachmentSummary(
        id: json['id'] as int? ?? 0,
        taskSubmissionId: json['task_submission_id'] as int?,
        kind: json['kind'] as String? ?? 'brief',
        originalName: json['original_name'] as String? ?? 'file',
        mimeType: json['mime_type'] as String? ?? 'application/octet-stream',
        sizeBytes: json['size_bytes'] as int? ?? 0,
        createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      );

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class TaskCommentSummary {
  final int id;
  final int authorUserId;
  final String? authorName;
  final String body;
  final DateTime? createdAt;

  TaskCommentSummary({
    required this.id,
    required this.authorUserId,
    this.authorName,
    required this.body,
    this.createdAt,
  });

  factory TaskCommentSummary.fromJson(Map<String, dynamic> json) => TaskCommentSummary(
        id: json['id'] as int? ?? 0,
        authorUserId: json['author_user_id'] as int? ?? 0,
        authorName: json['author_name'] as String?,
        body: json['body'] as String? ?? '',
        createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      );
}

class TaskDetailResponse {
  final TaskSummary summary;
  final List<TaskChecklistEntry> checklistTemplate;
  final List<TaskAssignmentSummary> assignments;
  final List<TaskSubmissionSummary> submissions;
  final List<TaskAttachmentSummary> attachments;
  final List<TaskCommentSummary> comments;

  TaskDetailResponse({
    required this.summary,
    required this.checklistTemplate,
    required this.assignments,
    required this.submissions,
    required this.attachments,
    required this.comments,
  });

  factory TaskDetailResponse.fromJson(Map<String, dynamic> json) {
    final rawSummary = TaskSummary.fromJson(json);

    final rawChecklistTemplate = json['checklist_template'];
    final templates = <TaskChecklistEntry>[];
    if (rawChecklistTemplate is List) {
      for (final item in rawChecklistTemplate) {
        if (item is Map<String, dynamic>) {
          templates.add(TaskChecklistEntry.fromJson(item));
        } else if (item is String) {
          templates.add(TaskChecklistEntry(label: item, done: false));
        }
      }
    }

    final rawAssignments = json['assignments'];
    final assignments = <TaskAssignmentSummary>[];
    if (rawAssignments is List) {
      for (final a in rawAssignments) {
        if (a is Map<String, dynamic>) {
          assignments.add(TaskAssignmentSummary.fromJson(a));
        }
      }
    }

    final rawSubmissions = json['submissions'];
    final submissions = <TaskSubmissionSummary>[];
    if (rawSubmissions is List) {
      for (final s in rawSubmissions) {
        if (s is Map<String, dynamic>) {
          submissions.add(TaskSubmissionSummary.fromJson(s));
        }
      }
    }

    final rawAttachments = json['attachments'];
    final attachments = <TaskAttachmentSummary>[];
    if (rawAttachments is List) {
      for (final att in rawAttachments) {
        if (att is Map<String, dynamic>) {
          attachments.add(TaskAttachmentSummary.fromJson(att));
        }
      }
    }

    final rawComments = json['comments'];
    final comments = <TaskCommentSummary>[];
    if (rawComments is List) {
      for (final c in rawComments) {
        if (c is Map<String, dynamic>) {
          comments.add(TaskCommentSummary.fromJson(c));
        }
      }
    }

    return TaskDetailResponse(
      summary: rawSummary,
      checklistTemplate: templates,
      assignments: assignments,
      submissions: submissions,
      attachments: attachments,
      comments: comments,
    );
  }
}

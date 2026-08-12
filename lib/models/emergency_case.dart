import 'package:equatable/equatable.dart';
import '../core/json_parsing.dart';

class EmergencyUserRelation extends Equatable {
  final bool isCreator;
  final bool isParticipant;
  const EmergencyUserRelation({required this.isCreator, required this.isParticipant});

  factory EmergencyUserRelation.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const EmergencyUserRelation(isCreator: false, isParticipant: false);
    }
    return EmergencyUserRelation(
      isCreator: json['is_creator'] as bool? ?? false,
      isParticipant: json['is_participant'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [isCreator, isParticipant];
}

class EmergencyPersonRef extends Equatable {
  final int id;
  final String name;
  const EmergencyPersonRef({required this.id, required this.name});

  factory EmergencyPersonRef.fromJson(Map<String, dynamic> json) => EmergencyPersonRef(
        id: parseIntSafe(json['id']) ?? 0,
        name: json['name'] as String? ?? '',
      );

  @override
  List<Object?> get props => [id, name];
}

class EmergencyGroupRef extends Equatable {
  final int id;
  final String name;
  const EmergencyGroupRef({required this.id, required this.name});

  factory EmergencyGroupRef.fromJson(Map<String, dynamic> json) => EmergencyGroupRef(
        id: parseIntSafe(json['id']) ?? 0,
        name: json['name'] as String? ?? '',
      );

  @override
  List<Object?> get props => [id, name];
}

/// Present on my-participations / cases(you-joined) responses.
class MyParticipationInfo extends Equatable {
  final bool isResolvedByUser;
  final String? acceptedAt;
  final String? resolvedAt;
  const MyParticipationInfo({required this.isResolvedByUser, this.acceptedAt, this.resolvedAt});

  factory MyParticipationInfo.fromJson(Map<String, dynamic> json) => MyParticipationInfo(
        isResolvedByUser: json['is_resolved_by_user'] as bool? ?? false,
        acceptedAt: json['accepted_at'] as String?,
        resolvedAt: json['resolved_at'] as String?,
      );

  @override
  List<Object?> get props => [isResolvedByUser, acceptedAt, resolvedAt];
}

/// Only present on Rescue Requests (inbox) responses — tells you whether
/// and how *you* responded to this specific request.
class RescueNotificationInfo extends Equatable {
  final int id;
  final bool isRead;
  final bool isResponded;
  final String? response; // 'accepted' | 'rejected' | null
  final int? notifRound;
  final String? sentAt;
  final String? respondedAt;
  final String? readAt;

  const RescueNotificationInfo({
    required this.id,
    required this.isRead,
    required this.isResponded,
    this.response,
    this.notifRound,
    this.sentAt,
    this.respondedAt,
    this.readAt,
  });

  factory RescueNotificationInfo.fromJson(Map<String, dynamic> json) => RescueNotificationInfo(
        id: parseIntSafe(json['id']) ?? 0,
        isRead: json['is_read'] as bool? ?? false,
        isResponded: json['is_responded'] as bool? ?? false,
        response: json['response'] as String?,
        notifRound: parseIntSafe(json['notif_round']),
        sentAt: json['sent_at'] as String?,
        respondedAt: json['responded_at'] as String?,
        readAt: json['read_at'] as String?,
      );

  @override
  List<Object?> get props => [id, isRead, isResponded, response, notifRound, sentAt, respondedAt, readAt];
}

class PaginationMeta extends Equatable {
  final int currentPage;
  final int lastPage;
  final int total;
  const PaginationMeta({required this.currentPage, required this.lastPage, required this.total});

  factory PaginationMeta.fromJson(Map<String, dynamic> json) => PaginationMeta(
        currentPage: parseIntSafe(json['current_page']) ?? 1,
        lastPage: parseIntSafe(json['last_page']) ?? 1,
        total: parseIntSafe(json['total']) ?? 0,
      );

  bool get hasMore => currentPage < lastPage;

  @override
  List<Object?> get props => [currentPage, lastPage, total];
}

/// A single emergency case, shaped to match every context it shows up in
/// across the collection (SOS response, my-case, my-reports,
/// my-participations, rescue-requests, explore, cases/{id}). Fields that a
/// given endpoint doesn't return are simply null — always null-check the
/// optional ones before reading them in the UI.
class EmergencyCase extends Equatable {
  final int id;
  final String caseType;
  final String? customText;
  final String severity; // low | medium | high | critical
  final String status; // new | in_progress | completed_quota | resolved | false
  final String statusCategory; // open | closed
  final bool isClosed;
  final bool? isFalse;
  final double? locationLat;
  final double? locationLng;
  final int? requiredRescuers;
  final String? createdAt;
  final String? closedAt;
  final EmergencyUserRelation userRelation;
  final int? retryCount;
  final int? maxRetries;
  final bool? canRetry;
  final int? participationsCount;
  final EmergencyPersonRef? reporter;
  final EmergencyGroupRef? group;
  final MyParticipationInfo? myParticipation;
  final RescueNotificationInfo? notification;
  final bool? canRespond;
  final bool? hasRescueRequest;
  final String? chatContext;
  final bool? chatAccess;
  final String? membershipType;
  final bool? isTemporaryGuest;

  const EmergencyCase({
    required this.id,
    this.caseType = '',
    this.customText,
    this.severity = '',
    this.status = '',
    this.statusCategory = '',
    this.isClosed = false,
    this.isFalse,
    this.locationLat,
    this.locationLng,
    this.requiredRescuers,
    this.createdAt,
    this.closedAt,
    this.userRelation = const EmergencyUserRelation(isCreator: false, isParticipant: false),
    this.retryCount,
    this.maxRetries,
    this.canRetry,
    this.participationsCount,
    this.reporter,
    this.group,
    this.myParticipation,
    this.notification,
    this.canRespond,
    this.hasRescueRequest,
    this.chatContext,
    this.chatAccess,
    this.membershipType,
    this.isTemporaryGuest,
  });

  factory EmergencyCase.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as String? ?? '';
    const closedStatuses = {'resolved', 'false'};
    return EmergencyCase(
      id: parseIntSafe(json['id']) ?? 0,
      caseType: json['case_type'] as String? ?? '',
      customText: json['custom_text'] as String?,
      severity: json['severity'] as String? ?? '',
      status: status,
      statusCategory:
          json['status_category'] as String? ?? (closedStatuses.contains(status) ? 'closed' : 'open'),
      isClosed: (json['status'] == 'resolved') as bool? ?? closedStatuses.contains(status),
      isFalse: (json['status'] == 'false') as bool? ?? false,
      locationLat: parseDoubleSafe(json['location_lat']),
      locationLng: parseDoubleSafe(json['location_lng']),
      requiredRescuers: parseIntSafe(json['required_rescuers']),
      createdAt: json['created_at'] as String?,
      closedAt: json['closed_at'] as String?,
      userRelation: EmergencyUserRelation.fromJson(json['user_relation'] as Map<String, dynamic>?),
      retryCount: parseIntSafe(json['retry_count']),
      maxRetries: parseIntSafe(json['max_retries']),
      canRetry: json['can_retry'] as bool?,
      participationsCount: parseIntSafe(json['participations_count']),
      reporter:
          json['reporter'] != null ? EmergencyPersonRef.fromJson(json['reporter'] as Map<String, dynamic>) : null,
      group: json['group'] != null ? EmergencyGroupRef.fromJson(json['group'] as Map<String, dynamic>) : null,
      myParticipation: json['my_participation'] != null
          ? MyParticipationInfo.fromJson(json['my_participation'] as Map<String, dynamic>)
          : null,
      notification: json['notification'] != null
          ? RescueNotificationInfo.fromJson(json['notification'] as Map<String, dynamic>)
          : null,
      canRespond: json['can_respond'] as bool?,
      hasRescueRequest: json['has_rescue_request'] as bool?,
      chatContext: json['chat_context'] as String?,
      chatAccess: json['chat_access'] as bool?,
      membershipType: json['membership_type'] as String?,
      isTemporaryGuest: json['is_temporary_guest'] as bool?,
    );
  }

  /// Only exposes the fields that legitimately change after an action
  /// (retry / resolve / accept / reject) — the partial responses those
  /// actions return don't repeat fields like `case_type` or `group`, so
  /// everything else is carried over from the original object.
  EmergencyCase copyWith({
    String? status,
    String? statusCategory,
    bool? isClosed,
    String? closedAt,
    int? retryCount,
    int? maxRetries,
    bool? canRetry,
    EmergencyUserRelation? userRelation,
    RescueNotificationInfo? notification,
    bool? canRespond,
    MyParticipationInfo? myParticipation,
  }) {
    return EmergencyCase(
      id: id,
      caseType: caseType,
      customText: customText,
      severity: severity,
      status: status ?? this.status,
      statusCategory: statusCategory ?? this.statusCategory,
      isClosed: isClosed ?? this.isClosed,
      isFalse: isFalse,
      locationLat: locationLat,
      locationLng: locationLng,
      requiredRescuers: requiredRescuers,
      createdAt: createdAt,
      closedAt: closedAt ?? this.closedAt,
      userRelation: userRelation ?? this.userRelation,
      retryCount: retryCount ?? this.retryCount,
      maxRetries: maxRetries ?? this.maxRetries,
      canRetry: canRetry ?? this.canRetry,
      participationsCount: participationsCount,
      reporter: reporter,
      group: group,
      myParticipation: myParticipation ?? this.myParticipation,
      notification: notification ?? this.notification,
      canRespond: canRespond ?? this.canRespond,
      hasRescueRequest: hasRescueRequest,
      chatContext: chatContext,
      chatAccess: chatAccess,
      membershipType: membershipType,
      isTemporaryGuest: isTemporaryGuest,
    );
  }

  bool get isNew => status == 'new';
  bool get isInProgress => status == 'in_progress';
  bool get isCompletedQuota => status == 'completed_quota';
  bool get isResolved => status == 'resolved';
  bool get isFalseAlarm => status == 'false';
  bool get isOpen => statusCategory == 'open';

  @override
  List<Object?> get props => [
        id,
        caseType,
        customText,
        severity,
        status,
        statusCategory,
        isClosed,
        isFalse,
        locationLat,
        locationLng,
        requiredRescuers,
        createdAt,
        closedAt,
        userRelation,
        retryCount,
        maxRetries,
        canRetry,
        participationsCount,
        reporter,
        group,
        myParticipation,
        notification,
        canRespond,
        hasRescueRequest,
        chatContext,
        chatAccess,
        membershipType,
        isTemporaryGuest,
      ];
}
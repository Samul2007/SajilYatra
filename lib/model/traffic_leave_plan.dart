import 'dart:math' as math;

/// A single planned trip. Times are stored as epoch milliseconds across platforms.
class TrafficLeavePlan {
  final String from, to, trafficUrl, title, body;
  final DateTime arrivalAt, leaveAt, checkedAt;
  final int trafficSeconds, walkingMinutes, waitingMinutes;

  const TrafficLeavePlan({
    required this.from,
    required this.to,
    required this.trafficUrl,
    required this.title,
    required this.body,
    required this.arrivalAt,
    required this.leaveAt,
    required this.checkedAt,
    required this.trafficSeconds,
    required this.walkingMinutes,
    required this.waitingMinutes,
  });

  // Road speeds are for cars. Allow extra time for bus stops and boarding.
  static DateTime calculateLeave(
    DateTime arrival,
    int seconds,
    int walking,
    int waiting,
  ) => arrival.subtract(
    Duration(seconds: (seconds * 1.15).ceil() + (walking + waiting) * 60),
  );

  int get rideMinutes => math.max(1, (trafficSeconds / 60).ceil());

  TrafficLeavePlan updated(int seconds, DateTime now) => TrafficLeavePlan(
    from: from,
    to: to,
    trafficUrl: trafficUrl,
    title: title,
    body: body,
    arrivalAt: arrivalAt,
    leaveAt: calculateLeave(arrivalAt, seconds, walkingMinutes, waitingMinutes),
    checkedAt: now,
    trafficSeconds: seconds,
    walkingMinutes: walkingMinutes,
    waitingMinutes: waitingMinutes,
  );

  Map<String, dynamic> toJson() => {
    'from': from,
    'to': to,
    'trafficUrl': trafficUrl,
    'title': title,
    'body': body,
    'arrivalMs': arrivalAt.millisecondsSinceEpoch,
    'leaveMs': leaveAt.millisecondsSinceEpoch,
    'checkedMs': checkedAt.millisecondsSinceEpoch,
    'trafficSeconds': trafficSeconds,
    'walkingMinutes': walkingMinutes,
    'waitingMinutes': waitingMinutes,
  };

  factory TrafficLeavePlan.fromJson(
    Map<String, dynamic> json,
  ) => TrafficLeavePlan(
    from: json['from'] as String,
    to: json['to'] as String,
    trafficUrl: json['trafficUrl'] as String,
    title: json['title'] as String,
    body: json['body'] as String,
    arrivalAt: DateTime.fromMillisecondsSinceEpoch(json['arrivalMs'] as int),
    leaveAt: DateTime.fromMillisecondsSinceEpoch(json['leaveMs'] as int),
    checkedAt: DateTime.fromMillisecondsSinceEpoch(json['checkedMs'] as int),
    trafficSeconds: json['trafficSeconds'] as int,
    walkingMinutes: json['walkingMinutes'] as int,
    waitingMinutes: json['waitingMinutes'] as int,
  );
}

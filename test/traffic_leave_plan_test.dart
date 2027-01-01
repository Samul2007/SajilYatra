import 'package:flutter_test/flutter_test.dart';
import 'package:sajilyatra/model/traffic_leave_plan.dart';

void main() {
  test('leave time includes traffic, bus allowance, walking and waiting', () {
    final arrival = DateTime(2026, 12, 31, 9);
    expect(
      TrafficLeavePlan.calculateLeave(arrival, 1200, 5, 4),
      DateTime(2026, 12, 31, 8, 28),
    );
  });

  test('saved plan round trips and updates when traffic changes', () {
    final arrival = DateTime(2026, 12, 31, 9);
    final checked = DateTime(2026, 12, 31, 8);
    final plan = TrafficLeavePlan(
      from: 'A',
      to: 'B',
      trafficUrl:
          'https://api.tomtom.com/routing/1/calculateRoute/1,2:3,4/json',
      title: 'Time to leave',
      body: 'Leave now',
      arrivalAt: arrival,
      leaveAt: TrafficLeavePlan.calculateLeave(arrival, 600, 5, 5),
      checkedAt: checked,
      trafficSeconds: 600,
      walkingMinutes: 5,
      waitingMinutes: 5,
    );
    final restored = TrafficLeavePlan.fromJson(plan.toJson());
    expect(restored.toJson(), plan.toJson());
    final updated = restored.updated(
      1200,
      checked.add(const Duration(minutes: 1)),
    );
    expect(updated.leaveAt.isBefore(restored.leaveAt), isTrue);
    expect(updated.trafficSeconds, 1200);
  });
}

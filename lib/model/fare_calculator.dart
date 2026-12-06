enum FareUserType {
  normal('Normal'),
  student('Student'),
  senior('Senior Citizen 60+');

  const FareUserType(this.label);
  final String label;
}

class FareCalculator {
  const FareCalculator._();

  static double calculate({
    required double distanceKm,
    required FareUserType userType,
  }) {
    final baseFare = switch (distanceKm) {
      <= 5 => 24.0,
      <= 10 => 33.0,
      <= 15 => 39.0,
      <= 20 => 44.0,
      _ => 50.0,
    };

    return switch (userType) {
      FareUserType.normal => baseFare,
      FareUserType.student => baseFare * 0.55,
      FareUserType.senior => baseFare * 0.5,
    };
  }
}

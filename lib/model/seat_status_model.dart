enum SeatStatus {
  empty('Empty'),
  standing('Standing'),
  packed('Packed');

  const SeatStatus(this.label);
  final String label;
}

/// What [onBoard] passengers means for a vehicle with [seats] seats.
SeatStatus suggestSeat(int onBoard, int seats) => onBoard >= seats * 1.4
    ? SeatStatus.packed
    : onBoard >= seats
    ? SeatStatus.standing
    : SeatStatus.empty;

class SeatUpdate {
  final SeatStatus status;
  final DateTime updatedAt;
  const SeatUpdate(this.status, this.updatedAt);
}

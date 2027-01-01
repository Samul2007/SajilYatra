import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/model/crowd_prediction_model.dart';
import 'package:sajilyatra/repository/staff_sync_repo.dart';

/// The line at the top of a shift: what the other person on this vehicle is
/// telling us. [alert] marks a delay or breakdown.
({String text, bool alert}) partnerStatus(
  Crew? crew, {
  required bool driving,
  required DateTime now,
}) {
  final other = driving ? crew?.conductor : crew?.driver;
  if (crew == null || other == null) {
    return (
      text: trNow(
        driving
            ? 'No conductor on this vehicle yet'
            : 'No driver on this vehicle yet',
      ),
      alert: false,
    );
  }
  if (driving) {
    final seat = crew.seat, at = crew.seatAt;
    final age = at == null ? null : now.difference(at);
    final String text;
    if (seat == null || age == null || age > crowdReportFresh) {
      text = trNow('Conductor on board: {}', [other]);
    } else if (age.inMinutes < 1) {
      text = trNow('Conductor: {}, just now', [trNow(seat.label)]);
    } else {
      text = trNow('Conductor: {}, {} min ago', [
        trNow(seat.label),
        age.inMinutes,
      ]);
    }
    return (text: text, alert: false);
  }
  return (
    text: [
      trNow('Driver on board: {}', [other]),
      if (crew.nextStop != null)
        trNow('Next stop: {}', [trNow(crew.nextStop!)]),
      if (crew.issue != null) trNow(crew.issue!),
    ].join(' · '),
    alert: crew.issue != null,
  );
}

import 'package:flutter/material.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/model/fare_calculator.dart';
import 'package:sajilyatra/model/fare_trip.dart';

class FareCalculatorScreen extends StatefulWidget {
  const FareCalculatorScreen({super.key});

  @override
  State<FareCalculatorScreen> createState() => _FareCalculatorScreenState();
}

class _FareCalculatorScreenState extends State<FareCalculatorScreen> {
  FareTrip _trip = FareTrip.samples.first;
  FareUserType _userType = FareUserType.normal;

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: kMuted),
        filled: true,
        fillColor: kCard,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: kViolet, width: 2),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fare = FareCalculator.calculate(
      distanceKm: _trip.distanceKm,
      userType: _userType,
    );

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: kText,
        elevation: 0,
        title: const Text('Calculate fare'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            const Text(
              'Official fare estimate',
              style: TextStyle(
                color: kText,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose a route and passenger type to estimate the fare.',
              style: TextStyle(color: kMuted, height: 1.4),
            ),
            const SizedBox(height: 24),
            DropdownButtonFormField<FareTrip>(
              value: _trip,
              decoration: _decoration('Route'),
              items: [
                for (final trip in FareTrip.samples)
                  DropdownMenuItem(value: trip, child: Text(trip.label)),
              ],
              onChanged: (trip) {
                if (trip != null) setState(() => _trip = trip);
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<FareUserType>(
              value: _userType,
              decoration: _decoration('Passenger type'),
              items: [
                for (final type in FareUserType.values)
                  DropdownMenuItem(value: type, child: Text(type.label)),
              ],
              onChanged: (type) {
                if (type != null) setState(() => _userType = type);
              },
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: kCardActive,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_trip.label,
                      style: const TextStyle(
                          color: kText, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('${_trip.distanceKm} km · ${_userType.label}',
                      style: const TextStyle(color: kMuted)),
                  const SizedBox(height: 4),
                  Text(
                    'Fare band: ${FareCalculator.distanceBand(_trip.distanceKm)}',
                    style: const TextStyle(color: kMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Rs. ${fare.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: kText,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Student fares use a 45% discount. Senior Citizen 60+ fares use a 50% discount.',
              style: TextStyle(color: kMuted, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

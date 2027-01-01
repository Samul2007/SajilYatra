# Traffic leave alerts

Open **Commuter Home → Traffic leave alerts**, or use the button in route search results. Select two stops on a direct route, an arrival date and time, and walking and waiting allowances. Check live traffic, then enable the alert and allow notifications.

## Local setup

Create an ignored `secrets.local.json` in the project root with your TomTom Routing API key.

```json
{"TOMTOM_API_KEY": "your-key-here"}
```

Android builds read this file automatically. You can also set the `TOMTOM_API_KEY` environment variable for Android builds. For iOS, or to pass the key directly to Flutter, run `flutter run --dart-define-from-file=secrets.local.json`.

Keep the key out of Git. Client builds contain the key, so restrict it and monitor usage in the TomTom dashboard.

## Timing

The planner uses TomTom's current road travel time, adds a 15% bus allowance and the selected walking and waiting times, then subtracts that duration from the desired arrival time. Android refreshes traffic approximately every 15 minutes and at the scheduled leave time. Device power management can delay alerts. iOS delivers a local notification and refreshes traffic when the app resumes. One alert can be active at a time.

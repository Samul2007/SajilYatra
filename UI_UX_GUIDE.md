# SajilYatra UI/UX guide: commuter, driver and conductor

This describes how the screens work in the project folder on 28 December 2026.
It was written from the code, not by clicking through every screen.

The team's `main` branch also has an **ETA planner** and **vehicle recognition from a photo**, which are not in this folder or this guide.

---

## 1. Who sees what

| User | How they become one | Where they land |
|---|---|---|
| Guest | "Continue as guest" | Choose your vehicle, then the map |
| Commuter | Sign up, no ID needed | Commuter Home |
| Student, Senior Citizen, Person with disability | Sign up and upload an ID | Commuter Home |
| Driver | Sign up as "Conductor / Driver", then pick Driver | Staff Home |
| Conductor | Sign up as "Conductor / Driver", then pick Conductor | Staff Home |

## 2. Shared by everyone

### Getting in

1. **Language screen:** choose English or Nepali, then "Get started" or "Log in".
2. **Choose your profile:** Commuter, Student, Senior Citizen, Person with disability, or Conductor / Driver.
3. **Create account:** name, email and phone number, then enter the 6-digit code. "Continue with Google" also works as a sign-up. Apple sign-up is not available yet.
4. **Log in later:** phone code, Google, or fingerprint / Face ID once turned on. There is no password.

Drivers and conductors have no guest button, because they need a real account.

### ID check

- The user picks **Take photo** or **Choose photo**.
- The status goes from "Not submitted" to "Pending", then "Verified" or "Rejected".
- There is no real reviewer yet. A debug build shows **Approve** and **Reject** buttons for demos.
- Changing your legal name resets the check.

### Profile and settings

The yellow circle with your initials, top right, opens it.

| Section | What is there |
|---|---|
| Profile | Personal details: name, legal name, email, phone, gender |
| Authentication | Fingerprint / Face ID, phone number, Google link, Log out |
| Language | English or Nepali |
| Home | Show tips on Home |
| Verification | ID check and profile type (staff can also "Switch role" there) |
| Saved & offline | Favourites, offline map, low-data mode |
| Safety | Emergency contacts, panic alert, SOS recordings, harassment reports |

---

## 3. Commuter

### Home

Three tabs at the bottom: **Home**, **Inbox**, **Activity**.

The Home tab shows, from top to bottom:
- A greeting with your first name.
- **"You are on …"** banner, only during a ride, with "Back to map" and **SOS**.
- The big **Ride** card. **Start** opens "Choose your vehicle".
- **Ask SajilYatra**, the AI assistant.
- **Ride again** (your last route), when you are not riding.
- **Finish your profile**, if email or gender is missing.
- A **Tip** card that changes every 8 seconds, with a "Try it" button on some tips.

### Choose your vehicle

Pick **Safa Tempo**, **Microbus** or **Big Bus**. The map opens showing only that type. Go back to pick another.

### Live map

| Part of the screen | What it does |
|---|---|
| Back arrow (top left) | Leaves the map |
| Sparkle and profile (top right) | AI assistant and settings |
| Blue dot | Where you are |
| Moving vehicle icons | Tap one and the camera follows it. Drag or tap the map to let go |
| Stops | Tap one to see its details |
| Orange squares | Informal stops. Tap to see which routes stop there |
| Round button, arrow icon | Nearby stops, closest first |
| Round button, money icon | Fare checker |
| Red SOS button | Only while you are on a vehicle |

After 7 PM, safe stops stand out with a shield and the others fade.

**Bottom panel** (drag it up or down, or tap the handle):
- **Search** button: Route finder.
- **Safe stops only** filter.
- **Favourites** you saved, with "See all".
- **Low-data mode** switch.
- **Stops near me**: stops within 500 m, on their own page.
- **Calculate fare**: a simple fare estimate (English only).

### Vehicle card

Tapping a vehicle turns the bottom panel into its card:
- Route, vehicle type, plate and operator.
- Minutes to the next stop, speed, and whether it is moving, stuck or stopped. The vehicle waits 15 seconds at each stop.
- The next stop and the ones after it.
- **Seats:** the conductor's report ("Empty", "Standing" or "Packed") with its time, or "likely … (predicted)".
- **Heart:** save the route as a favourite.
- **I'm on this vehicle** and **Report harassment**.

The vehicles on this map are **simulated**.

### On board

1. Tap **I'm on this vehicle**. The SOS button appears.
2. **Share my trip** opens the phone's share sheet with the vehicle, plate, a map link to where it is now and the next stop.
3. **Send link again**, **What they see** (a preview) and **Stop sharing** appear.
4. **I got off** ends the ride and saves it in Activity.

The shared link is one position, not a live page.

### Safety

- **SOS:** tap, then a 3-second countdown you can cancel. The app records audio and GPS and prepares messages to your emergency contacts (up to 3). **You still have to press Send** in each message. It also offers a button to call the police (100).
- **Panic alert:** optional. Shake the phone 3 times or press a volume button twice to send the alert quietly.
- **Report harassment:** vehicle, route, time and location are filled in. Add what happened and a photo or video.

### Route finder and journeys

- Type **From** and **To**, or choose **My location**. The swap button flips them.
- Recent and favourite stops are listed for quick picking.
- If one vehicle goes there, you see it with **Track on map**.
- If none does, or you start from **My location**, you see journeys (with walking and changes), sorted by **Fastest**, **Cheapest** or **Least walking**. Tap one to see a map with a colour for each vehicle and a dotted line for walking.

### AI assistant

Type or speak in English or Nepali. Speaking only fills the text box, so you press send yourself. Answers can offer **Open in Route finder**.

### Fares

- **Fare checker:** pick vehicle and stops. It shows distance, fare band, any concession and **You pay**.
- **Trip with several vehicles:** the fare for each leg and the total.
- **Fare notice:** the fare table, available offline.
- **Charged more? Report it:** enter what you paid. It is saved under "My overcharge reports".

### Inbox and Activity

- **Inbox:** your harassment and overcharge reports with their status. The number badge counts open ones.
- **Activity:** your rides, with the current one on top.

---

## 4. Driver and conductor: what they share

### First login

1. Sign up as **Conductor / Driver**.
2. **"What is your role on the vehicle?"** Pick **Driver** or **Conductor**.
3. Staff Home opens and asks for your ID.

### Staff Home

Same look as the commuter Home, with three tabs.

**Home** shows a greeting, a Driver or Conductor badge, the **Start shift** card and **Map & routes** (the commuter map).

The Start shift card:

| ID status | Card says | Tapping it |
|---|---|---|
| Not submitted | Upload your ID to start. | Opens the ID page |
| Pending | Waiting for ID approval. | Nothing (locked) |
| Rejected | Your ID was not approved. | Opens the ID page |
| Verified (card turns yellow) | Pick your route and vehicle | Opens the shift screen |

**Inbox** shows your ID status, your own reports, and a note that reports about your vehicle will appear once they are sent online.

**Activity** lists finished shifts: vehicle, route, date, start and end time, and length.

### Shift screen

1. Choose a **Route** and a **Vehicle**.
2. Tap **Start shift** and allow location.
3. A **"Shift is live"** box shows the start time, updates sent, coordinates and speed.
4. **"Corrected to the road (… m)"** appears when a drifted GPS point was moved onto the route.
5. A line says who else is on the same vehicle, for example "No conductor on this vehicle yet". Both people must pick the same vehicle.
6. The role tools appear below (sections 5 and 6).
7. **End shift** stops the location updates and saves the shift to Activity.

While a shift is running you cannot go back or change the route or vehicle. On Android a notification stays up to show that location is being shared.

---

## 5. Driver tools

Made to be read at a glance, so the text and buttons are large.

**Next stop card** (the biggest thing on screen):

| Button | What happens |
|---|---|
| Start trip | The card shows the next stop |
| Reached this stop | Moves to the following stop. At the last stop, the trip ends |
| End trip | Ends the trip early |

- The driver moves between stops **by tapping**. GPS does not do it.
- When a trip ends, the direction flips, so the next trip is the way back.

**Two counters:** time on shift and trips done.

**Report a delay:** Heavy traffic, Road blocked, or Vehicle stopped. Tap the chosen one again to clear it.

**Breakdown / emergency:** asks "Report a breakdown?" first. Afterwards the button becomes **"Breakdown fixed, clear the alert"**.

---

## 6. Conductor tools

**Fare calculator**
1. Pick **From** and **To**.
2. Set the number of **Passengers** with − and +.
3. It shows "Rs … for … passenger(s)" and the price each.

It uses the full fare. It does not apply student, senior or disability discounts.

**How full is the vehicle?** Three buttons: **Empty**, **Standing**, **Packed**. The vehicle card then shows this report, **on this phone only** for now (see section 7). It counts for 20 minutes, after which the card goes back to a prediction.

---

## 7. What actually reaches other phones

| Information | Other staff phone | Commuter phone |
|---|---|---|
| Who is on the vehicle | Sent online (Firestore), not tested for this guide | No |
| Driver's delay or breakdown | Sent online but not shown | **No** |
| Conductor's seat status | Sent online but not shown | **No**, only on the same phone |
| Driver's or conductor's GPS | No | **No**, kept on the phone |

---

## 8. Gaps worth fixing

1. The breakdown box says "Passengers and the Samiti will be told", but no passenger screen shows it.
2. Commuter map vehicles are simulated, so a real shift does not move them.
3. The shift vehicle list (Micro 12, Micro 5, Safa Tempo 4) does not match all the routes on the map, and any vehicle can be paired with any route.
4. **End trip** counts as a finished trip and flips the direction, even if the trip was cut short.
5. There are two fare tools for commuters (**Calculate fare** and **Fare checker**), which is confusing.
6. The route list screen (`route_directory_screen.dart`) and `shift_setup_screen.dart` are built but no button opens them.

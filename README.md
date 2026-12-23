# Hevy Insights (working title)

A feature for [Hevy](https://www.hevyapp.com), built as a module with a small container app around it. It combines your Hevy training history with Apple Health recovery data and turns it into a daily call (push, train as planned, or back off), charts of what is behind that call, and for each lift that has stopped improving, what most likely explains it and a routine change you can save in one tap. Built for Hevy Labs.

This is an independent project. It is not operated or endorsed by Hevy.

## Status

What exists today:

- **Hevy sign-in and sync**: "Connect with Hevy" (OAuth through the token broker) or a personal API key pasted into the app, either kept in the Keychain. Then a full history fetch, then incremental syncs from the change feed. Disconnecting deletes the Hevy data kept on the device.
- **Apple Health import**: sleep, heart rate variability and resting heart rate, plus logged food (calories, protein, carbs, fat) and body weight, read on the device and never sent anywhere.
- **Nutrition**: the last 7 days of eating against your own 4 weeks before, protein per kg of body weight, and the macro split. Food comes from whichever meal-logging app writes to Apple Health; Hevy's API has no nutrition data.
- **Daily call** with its evidence: each recovery input charted against your own last 4 weeks, and weekly training load against a usual week.
- **Correlations**: strength, volume, sleep and HRV over the last 90 days, each compared with what came before it (sleep, HRV, resting heart rate, calories, protein, carbs, sets). Each pair opens a chart of the days behind it. A pattern is only claimed when it is clearer than chance and is not just both sides drifting the same way, and it is never called a cause.
- **Lift cards**: on Today, a swipeable card for each main lift with its trend, the most likely explanation of a stall and its numbers, what to try, and the next medal. When many lifts stall together it says so, since that points at something they share.
- **Lifts**: for each main lift, charts of estimated one-rep max, heaviest weight, best set, session volume and sessions a week; personal records and set records; every past session; a stall detector; and seven plateau checks (training frequency, a repeated top set, shorter sleep or lower HRV, more work with weaker sessions, coming after the same muscles, eating less or low protein, and losing body weight).
- **Medals**: every personal record you have ever set, as a 3D medal. Gold is still your record, silver was the best of its calendar year, bronze has been beaten. The open medal turns under a finger and leans as you tilt the phone; tap one for the workout that earned it, how the record has grown, and a picture to share. Hevy's API does not return its medals, so they are worked out from the workouts using Hevy's published list of record types.
- **Next medals**: an unlit medal for each main lift with the sets that would earn it, and a range of weeks when the last 12 weeks show a clear pace. It says so when there is no pace to go by, and to save the attempt on a day the call is to back off.
- **Milestones**: steel and red medals for workouts done, weeks in a row, total weight lifted and whole pairs of plates on a barbell lift, in kilograms or pounds, with a bar for how far off the next ones are.
- **Medal moment**: a record or milestone from a new workout drops in on its ribbon the next time the app is opened and synced.
- **Routine changes**: a before-and-after preview, saved to Hevy as a new routine. Nothing existing is edited.
- **Did it work?**: each saved change is followed for 8 weeks from the first workout done with it, comparing the lift with the 5 weeks before. It never says the change is why.
- **Hevy's look, without the seams**: the same colours, charts, record lists, set tables and routine editor as the Hevy app, on one continuous page under a soft glow instead of divided by bars and grey bands. In light and dark, on phones and on both screens of an iPhone Duo.
- **Demo mode**: a made-up account run through the same pipeline, shown whenever no account is connected.

Not built yet: a widget.

Connecting with an API key and syncing have been used with a real account. "Connect with Hevy" and saving a routine have not yet; they are covered by unit tests against the published API schema.

## Principles

- A finding says "most likely", shows its evidence, and carries a confidence level.
- A repeated top set ranks below every other explanation that holds and is never high confidence, because a stuck lift nearly always repeats its weight.
- Training a lift rarely counts for less when it was trained just as rarely before the stall.
- When there is not enough data, the app says so.
- Fixed rules decide. No language model is involved.
- Health data stays on the device.
- Nothing in Hevy is overwritten. Changes are written as a new routine.
- Training guidance only. Not medical advice.

## Layout

| Path | What it is |
|---|---|
| `Core/` | Swift package with no UI: `HevyKit` (API client), `Engine` (rules), `InsightsData` (history mapping, cache, sync, routine changes), `DemoData`, and their tests |
| `Feature/` | Swift package: `InsightsFeature` (the screens), `Medals3D` (medals drawn with RealityKit, every shape and material generated in code), plus `HevyConnect` and `HealthImport`, two adapters a host may or may not need |
| `Feature/Sources/InsightsFeature/` | `Design` (the Hevy-style pieces every screen is built from), `Screens`, `Presentation` (wording and units), `Model` |
| `App/` | The container app. One file that hands the feature a Hevy account and a health source |
| `backend/token-broker/` | Cloudflare Worker that holds the OAuth client secret |

`Engine` imports only Foundation: no network, no database, no HealthKit. Every rule has a test.

## Adding the feature to another app

`InsightsFeature` does not know how sign-in or HealthKit work. The host supplies both through small protocols in `Feature/Sources/InsightsFeature/Hosting.swift`:

- `HevyAccount`: whether someone is signed in, and a `HevyClient` for them.
- `RecoverySource`: one `DailyHealth` per day.
- `NutritionSource` (optional): one `DailyNutrition` per day and a body weight, and optionally one body weight per day. Leave it out and the nutrition parts are not shown.

```swift
import InsightsFeature

@State private var model = InsightsModel(hevy: myAccount, recovery: myHealthSource, nutrition: myFoodLog)

var body: some View {
    InsightsView(model: model)   // the whole feature, with its own tabs
}
```

A host with its own navigation uses the screens directly: `InsightsTodayView`, `InsightsLiftsView`, `InsightsMedalsView` and `InsightsConnectionsView`, all driven by the same model.

To match the host's typeface, name a font it has registered. Without this the system font is used:

```swift
InsightsView(model: model)
    .insightsAppearance(InsightsAppearance(fontFamily: "Your Font"))
```

Every colour and size is in `Design/Theme.swift` and `Design/Appearance.swift`. The light colours were sampled from Hevy's published screenshots. No dark ones were found, so the dark colours are chosen to go with them.

The container app uses `ConnectedHevyAccount` from `HevyConnect` and `AppleHealthSource` from `HealthImport`. An app that already has a Hevy session, such as Hevy itself, would link `InsightsFeature` alone, wrap its session in a `HevyAccount` whose `canDisconnect` is false, and leave both adapters and the token broker out.

Medals may not match Hevy's own one for one: the first time an exercise is done sets the mark to beat and earns nothing here, a session earns each record once, and how Hevy treats either is not documented.

Known gap for a real integration: strings are not in a string catalog yet.

## Run the tests

```bash
swift test --package-path Core
```

## Run the app

Open `App/HevyInsights.xcodeproj` and run the `HevyInsights` scheme on an iPhone simulator with iOS 26 or later. With no configuration it runs on demo data.

Apple Health needs the HealthKit capability, which is already in `App/Config/HevyInsights.entitlements`. A simulator has no health data unless you add some in its Health app.

## Connect to Hevy

### With your own API key

The quickest way to use your own account, with nothing to set up. It needs Hevy Pro. Create a key at <https://developers.hevy.com/api-key>, then in the app open Sources, tap Connect next to Hevy and paste it. The key is checked with Hevy, kept in the device's Keychain, and deleted when you disconnect.

### With "Connect with Hevy"

For everyone else, including free accounts. Hevy's token endpoint requires a client secret, which cannot ship in an app. The token broker holds it.

1. Create an OAuth app at <https://developers.hevy.com/apps> with the scopes `read-workout`, `modify-routine`, `read-exercise` and `read-profile`, and no others. `modify-routine` already covers reading routines. Body measurements are not requested from Hevy: body weight comes from Apple Health and stays on the device.
2. Deploy the broker and give it the credentials:

   ```bash
   cd backend/token-broker
   npx wrangler deploy
   npx wrangler secret put HEVY_CLIENT_ID
   npx wrangler secret put HEVY_CLIENT_SECRET
   ```

3. On the Hevy app, register the redirect URI `https://<your-broker-host>/oauth/callback`.
4. Copy `App/Config/Secrets.example.xcconfig` to `App/Config/Secrets.xcconfig` and fill it in. That file is not tracked.

No secret, token or key belongs in this repository.

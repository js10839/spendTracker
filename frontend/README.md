# Spending Tracker Flutter App

This directory is the iOS and Android Flutter app. The previous React/Vite scaffold has been replaced. Product behavior and screen requirements are defined in [Spending-tracker.md](../Spending-tracker.md).

## Run locally

Install Flutter, then run from this directory:

```bash
flutter pub get
flutter run
```

Verify changes with:

```bash
flutter analyze
flutter test
```

`lib/main.dart` initializes Supabase Auth and the FastAPI clients when configured, then starts the app router. App data goes through FastAPI. The mobile app calls Supabase directly for Auth.

## Dashboard

Open **Dashboard** from the bottom navigation. Use the calendar selector to
browse a month, or choose **Past 30 days** to see the 30 days ending today,
including today. Switching back restores the previously selected calendar month.

Calendar months offer **Day**, **Week**, and **Month** charts. **Past 30 days**
always shows daily bars. All charts stack spending by payment method using
the same colors for Cash and each card. Tap a bar to see its net total and the
exact amount for each method. The other bars turn gray. Tap the same bar again
to clear the selection and restore all colors. Credits appear below zero.

Stack order follows total net spending across the chart's date range. Day and
Week share the selected month's order, Month uses the selected year, and
Past 30 days uses its rolling window. The highest-ranked spending segment
in each bar sits closest to zero.

**Income vs spending** shows six calendar months. The chart ends at the selected
month in calendar mode and at the current month in **Past 30 days** mode. Tap any
month in **Net by month** to view its income, spending, and net amount.

For signed-in members, `DashboardRepository` reads spending from
`GET /ledgers/{ledger_id}/dashboard`. It combines the daily buckets from each
calendar month that overlaps the rolling range. Income comes from
`GET /ledgers/{ledger_id}/income-records` and is grouped by month received.

### Guest preview and test data

The guest dashboard uses local data with a fixed date of August 24, 2026, so
**Past 30 days** covers July 26 through August 24. It runs without a backend,
Supabase credentials, or network access.

`lib/dashboard/dashboard_preview_data.dart` provides local August 2026 sample
transactions and `DashboardPreviewData.monthlySpending`, a map matching the
dashboard API's `monthly_spending` section. Import it with
`package:spending_tracker/dashboard/dashboard_preview_data.dart`.
It contains 2–4 purchases on 29 days, with two empty days, four payment methods
(including Cash), daily totals, and colored payment-method breakdowns.
The full-month fixture ends August 31, 2026. It reuses Home's card names and
colors and has its own transaction set.

## Calendar requests

`ApiClient` sends JSON requests using a token supplied by the caller.
`HttpCalendarDataSource` calls `GET /ledgers/{ledger_id}/calendar` with
`anchor_date` and an optional `payment_method_id`. FastAPI resolves the month or
card cycle and returns ordered daily transactions (including items), income,
notes, card closings, dot counts/colors and integer-cent totals. Filtering,
grouping, recurrence and billing calculations run in PostgreSQL via
parameterized raw SQL. The frontend decodes the response and handles interaction state.

`All` omits the card parameter. A selected card limits transactions to that card;
only Cashback income linked to that card is included (planned and received).
All mode includes Paycheck, Cashback and Other income, and every wallet card's
closing events. Card mode shows only the selected card's closing events. Memos belong
to individual transactions and are saved through
`PATCH /ledgers/{ledger_id}/transactions/{transaction_id}/memo`.

Construct the controller with an existing access token and ledger ID:

```dart
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar.dart';

final api = ApiClient(
  baseUrl: Uri.parse(backendUrl),
  accessToken: () => existingAccessToken,
);
final calendar = CalendarController(
  ledgerId: existingLedgerId,
  dataSource: HttpCalendarDataSource(api),
);
await calendar.refresh();
// Observe calendar.changes, with calendar.state as the initial snapshot.
// window is null until the first successful response.
// Bind selectCard(id/null), previousPeriod(), nextPeriod(), jumpToDate(date),
// goToToday(), selectDate(date), and refresh().
// state.selectedDay contains the already-loaded details; day clicks do no I/O.
// Later, on teardown:
calendar.dispose();
api.close();
```

The base URL is the FastAPI server, not the Supabase URL. A caller can supply
configuration through `String.fromEnvironment('API_BASE_URL')` or another app
configuration mechanism. Android emulators typically reach the development
machine through `http://10.0.2.2:8000`; a device needs a reachable host URL.
Use HTTPS for deployed backends. Local HTTP access may need platform-specific
development configuration, and browser access needs matching backend CORS setup.

The token callback is read on every request. It may return a token asynchronously,
but this code does not log in, persist tokens, refresh tokens, or retry 401s.
Supply a user access token, not a Supabase API key. Missing tokens fail before
sending a request. Backend failures expose `ApiException.statusCode` and `detail`;
transport errors, timeouts, and invalid JSON also propagate to calendar state.
Callers retain ownership of an explicitly injected `http.Client` and must close it.

Navigation uses the previous/next anchor dates returned by the server. Disable
those buttons while loading or in an error state; their actions are no-ops then.
Card switching keeps the highlighted date. Previous/next highlights today if it
belongs to the returned period, otherwise its first day. A rejected/removed card
is an explicit error; the UI can offer retry or `selectCard(null)` to return to All.
Stale responses cannot overwrite newer selections.

Only date parsing and Sunday-first grid padding remain local. Treat dates as
year/month/day values; do not convert their UTC containers to another timezone.
Deploy the calendar backend endpoint before a frontend version that uses it.

Run the request and calendar tests without a server or credentials:

```bash
flutter test test/api_client_test.dart test/http_calendar_data_source_test.dart test/calendar_dates_test.dart test/calendar_controller_test.dart
```

Before a store release, replace the generated `com.example` Android application ID and iOS bundle identifier with the team's chosen identifiers.

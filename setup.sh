#!/usr/bin/env bash
# Growth Dashboard: one-time setup for YOUR Google Cloud project.
#
# What it does (nothing else):
#   1. Checks billing is on for the project.
#   2. Turns on BigQuery and the BigQuery Data Transfer Service.
#   3. Creates the `google_ads` dataset for the Google Ads import.
#   4. Gives the dashboard's service account READ-ONLY access:
#        roles/bigquery.dataViewer  (read tables)
#        roles/bigquery.jobUser     (run read queries)
#   5. Adds a monthly budget alert (emails only, never stops anything).
#
# Usage (Cloud Shell):
#   bash setup.sh --project my-project --location US --dashboard gd-acme-x1y2z3@growthdash.iam.gserviceaccount.com [--budget 50] [--yes]
#
# To undo step 4 later: IAM & Admin → IAM → remove the dashboard's email.
set -euo pipefail

PROJECT_ID="" LOCATION="US" DASHBOARD="" BUDGET="50" ASSUME_YES=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)   PROJECT_ID="${2:-}"; shift 2 ;;
    --location)  LOCATION="${2:-}"; shift 2 ;;
    --dashboard) DASHBOARD="${2:-}"; shift 2 ;;
    --budget)    BUDGET="${2:-}"; shift 2 ;;
    --yes|-y)    ASSUME_YES=1; shift ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

fail() { echo; echo "❌ $*" >&2; exit 1; }
step() { echo; echo "▶ $*"; }

[[ "$PROJECT_ID" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]] || fail "--project must be your Google Cloud project ID (e.g. acme-analytics)."
[[ "$LOCATION" == "US" || "$LOCATION" == "EU" ]] || fail "--location must be US or EU."
[[ "$DASHBOARD" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]@[a-z0-9-]+\.iam\.gserviceaccount\.com$ ]] || fail "--dashboard must be the service-account email shown in the dashboard."
[[ "$BUDGET" =~ ^[0-9]+$ ]] || fail "--budget must be a whole number of US dollars."
command -v gcloud >/dev/null && command -v bq >/dev/null || fail "Run this in Google Cloud Shell (it needs gcloud and bq)."

cat <<EOF

Growth Dashboard setup
  Project:        $PROJECT_ID
  Data location:  $LOCATION
  Read-only for:  $DASHBOARD
  Budget alert:   \$$BUDGET / month
EOF

if [[ $ASSUME_YES -ne 1 ]]; then
  # When piped (curl | bash) stdin is the script itself, so ask on the terminal.
  read -r -p "Continue? [Y/n] " answer </dev/tty || answer="n"
  [[ -z "$answer" || "$answer" =~ ^[Yy] ]] || fail "Cancelled. Nothing was changed."
fi

step "Checking the project and billing"
gcloud projects describe "$PROJECT_ID" --format="value(projectId)" >/dev/null 2>&1 \
  || fail "Can't open project $PROJECT_ID. Check the ID, and that you're signed in to Cloud Shell with an account that owns it."
BILLING_ENABLED="$(gcloud billing projects describe "$PROJECT_ID" --format="value(billingEnabled)" 2>/dev/null || true)"
[[ "$BILLING_ENABLED" == "True" ]] \
  || fail "Billing is off for $PROJECT_ID. Turn it on here, then run this again: https://console.cloud.google.com/billing/linkedaccount?project=$PROJECT_ID"
gcloud config set project "$PROJECT_ID" >/dev/null 2>&1

step "Turning on BigQuery and the Data Transfer Service (can take a minute)"
gcloud services enable bigquery.googleapis.com bigquerydatatransfer.googleapis.com --project "$PROJECT_ID"

step "Creating the google_ads dataset in $LOCATION"
if bq --project_id="$PROJECT_ID" show --format=none "$PROJECT_ID:google_ads" >/dev/null 2>&1; then
  echo "  Already exists. Keeping it."
else
  bq --project_id="$PROJECT_ID" --location="$LOCATION" mk --dataset \
    --description "Google Ads import for Growth Dashboard" "$PROJECT_ID:google_ads" >/dev/null
  echo "  Created."
fi

step "Giving the dashboard read-only access"
for ROLE in roles/bigquery.dataViewer roles/bigquery.jobUser; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:$DASHBOARD" --role="$ROLE" --condition=None --quiet >/dev/null
  echo "  Granted $ROLE"
done

step "Adding a \$$BUDGET/month budget alert"
BILLING_ACCOUNT="$(gcloud billing projects describe "$PROJECT_ID" --format="value(billingAccountName)" | sed 's#billingAccounts/##')"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)")"
if gcloud services enable billingbudgets.googleapis.com --project "$PROJECT_ID" >/dev/null 2>&1 \
  && gcloud billing budgets create --billing-account="$BILLING_ACCOUNT" \
       --display-name="Growth Dashboard ($PROJECT_ID)" --budget-amount="${BUDGET}USD" \
       --filter-projects="projects/$PROJECT_NUMBER" \
       --threshold-rule=percent=0.5 --threshold-rule=percent=0.9 --threshold-rule=percent=1.0 >/dev/null 2>&1; then
  echo "  Alert emails go to the billing account's admins."
else
  echo "  ⚠ Skipped: creating budgets needs the Billing Account Administrator role. Everything else is done."
fi

echo
echo "✅ Setup complete. Go back to the dashboard and click Verify."

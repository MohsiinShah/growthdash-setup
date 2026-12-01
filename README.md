# Growth Dashboard: Cloud project setup

A short script that prepares **your** Google Cloud project for Growth Dashboard.
Run it in [Google Cloud Shell](https://shell.cloud.google.com/?show=terminal). The dashboard's
setup page gives you the exact command with your values filled in.

## What it does

1. Checks that billing is on for your project
2. Turns on BigQuery and the BigQuery Data Transfer Service
3. Creates a `google_ads` dataset for the Google Ads import
4. Gives the dashboard's service account **read-only** access:
   - `roles/bigquery.dataViewer`: read tables
   - `roles/bigquery.jobUser`: run read queries
5. Adds a monthly budget alert (emails only; it never stops anything)

It asks for confirmation before changing anything, and it never deletes data or grants write access.

## Usage

```bash
bash setup.sh --project YOUR_PROJECT_ID --location US --dashboard YOUR_DASHBOARD_EMAIL
```

| Option | Meaning |
|---|---|
| `--project` | Your Google Cloud project ID |
| `--location` | `US` or `EU`: where BigQuery data is stored. Choose once. |
| `--dashboard` | The service-account email shown on the dashboard's setup page |
| `--budget` | Monthly budget alert in USD (default 50) |
| `--yes` | Skip the confirmation prompt |

## Removing access

Google Cloud console → **IAM & Admin → IAM** → find the dashboard's email → **Remove access**.

"""Import mode refresh: run sql/itel.sql once in BigQuery and write data/itel.json.

Runs in GitHub Actions (see .github/workflows/refresh.yml). Credentials come from the
GCP_SA_KEY secret via google-github-actions/auth, so nothing secret is in the repo.
Local run (optional):  pip install google-cloud-bigquery
                       gcloud auth application-default login
                       python scripts/refresh.py
"""
import json
import os
import pathlib
import sys

from google.cloud import bigquery

ROOT = pathlib.Path(__file__).resolve().parents[1]
PROJECT = os.environ.get("BQ_PROJECT", "e-smart-433113")
MAX_GB = float(os.environ.get("MAX_GB", "2"))   # safety cap per refresh
START = os.environ.get("ITEL_START", "2026-12-01")   # first sales day shown (ITEL launch in Region 5)

sql = (ROOT / "sql" / "itel.sql").read_text(encoding="utf-8").replace("@@START@@", START)
if "@@" in sql:
    sys.exit("unfilled placeholder in sql/itel.sql")
client = bigquery.Client(project=PROJECT, location="asia-southeast2")

dry = client.query(sql, job_config=bigquery.QueryJobConfig(dry_run=True, use_query_cache=False))
gb = dry.total_bytes_processed / 1e9
print(f"dry run: will scan {gb:.2f} GB")
if gb > MAX_GB:
    sys.exit(f"aborting: scan {gb:.2f} GB is above MAX_GB={MAX_GB}")

job = client.query(sql, job_config=bigquery.QueryJobConfig(
    maximum_bytes_billed=int(MAX_GB * 1e9), labels={"app": "itel-dashboard"}))
data = json.loads(next(iter(job.result()))["j"])
print(f"billed {job.total_bytes_billed / 1e9:.2f} GB · stores {len(data['stores'])} · sales rows {len(data['sales'])} · "
      f"stock rows {len(data['stock'])} · today rows {len(data['today'])} · payment rows {len(data['pay'])}")
out = ROOT / "data" / "itel.json"
out.parent.mkdir(exist_ok=True)
out.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
print(f"wrote {out.relative_to(ROOT)} ({out.stat().st_size / 1024:.1f} KB)")

---
name: stats-aggregator
version: 1.0.0
description: "Computes run statistics and writes to result_run_stats table"
user-invocable: false
metadata:
  openclaw:
    requires:
      bins: [python3, jq]
      env: [RUN_ID, ICP_CONFIG_PATH]
---

# Stats Aggregator

Computes aggregate statistics for the current run and prepares them for database storage.

## Usage

```bash
python3 -c '
import json
import subprocess
import os
import yaml
from datetime import datetime, timezone

RUN_ID = os.environ["RUN_ID"]

# Load ICP config
icp_config_path = os.environ.get("ICP_CONFIG_PATH", "workspace/config/icp-config.yml")
with open(icp_config_path) as f:
    icp_config = yaml.safe_load(f)

# Query all leads for this run
result = subprocess.run([
    "python3", "scripts/data_writer.py", "query",
    "--table", "result_discovered_leads",
    "--where", json.dumps({"run_id": RUN_ID}),
    "--limit", "1000"
], capture_output=True, text=True)

leads_data = json.loads(result.stdout)
leads = leads_data.get("records", [])

# Count by approval status
leads_discovered = len(leads)
leads_approved = sum(1 for l in leads if l.get("approval_status") == "approved")
leads_rejected = sum(1 for l in leads if l.get("approval_status") == "rejected")
leads_pending = sum(1 for l in leads if l.get("approval_status") == "pending")

# Query outreach history
outreach_result = subprocess.run([
    "python3", "scripts/data_writer.py", "query",
    "--table", "result_outreach_history",
    "--where", json.dumps({"run_id": RUN_ID}),
    "--limit", "1000"
], capture_output=True, text=True)

outreach_data = json.loads(outreach_result.stdout)
outreach_records = outreach_data.get("records", [])

emails_sent = sum(1 for r in outreach_records if r.get("status") == "sent")
emails_failed = sum(1 for r in outreach_records if r.get("status") == "failed")

# Determine trigger type (check if this was scheduled or manual)
# For now, default to "scheduled" — this could be passed as env var
trigger_type = os.environ.get("TRIGGER_TYPE", "scheduled")

# Compute average match score
avg_match_score = sum(l.get("match_score", 0) for l in leads) / len(leads) if leads else 0

stats = {
    "icp_config_json": icp_config,
    "leads_discovered": leads_discovered,
    "leads_approved": leads_approved,
    "leads_rejected": leads_rejected,
    "leads_pending": leads_pending,
    "emails_sent": emails_sent,
    "emails_failed": emails_failed,
    "avg_match_score": round(avg_match_score, 2),
    "trigger_type": trigger_type
}

# Save as single-item array (for bulk write)
with open("/tmp/run_stats.json", "w") as f:
    json.dump([stats], f, indent=2)

print(json.dumps(stats, indent=2))
'
```

## Expected Output

`/tmp/run_stats.json`:

```json
[
  {
    "icp_config_json": {
      "target_job_titles": ["VP of Sales", "Director of Business Development"],
      "target_industries": ["SaaS", "Technology"],
      "company_size_range": ["51-200", "201-500"],
      "target_locations": ["United States", "United Kingdom"],
      "keywords": ["B2B", "enterprise sales"]
    },
    "leads_discovered": 50,
    "leads_approved": 15,
    "leads_rejected": 12,
    "leads_pending": 23,
    "emails_sent": 13,
    "emails_failed": 2,
    "avg_match_score": 67.8,
    "trigger_type": "scheduled"
  }
]
```

Console output:

```json
{
  "icp_config_json": {...},
  "leads_discovered": 50,
  "leads_approved": 15,
  "leads_rejected": 12,
  "leads_pending": 23,
  "emails_sent": 13,
  "emails_failed": 2,
  "avg_match_score": 67.8,
  "trigger_type": "scheduled"
}
```

## Error Handling

- If database query fails → exit with error
- If no leads found → set all counts to 0 (not an error)
- If ICP config missing → use empty object

## Notes

- This skill queries the database to aggregate stats, so it depends on prior steps writing data
- The stats are written to the database in a separate step after this skill completes
- Useful for tracking performance over time and identifying trends

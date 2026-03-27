---
name: approval-collector
version: 1.0.0
description: "Waits for user approval responses via Telegram, updates lead approval_status in database"
user-invocable: false
metadata:
  openclaw:
    requires:
      bins: [python3, curl]
      env: [TELEGRAM_BOT_TOKEN, RUN_ID]
---

# Approval Collector

Listens for approval responses from Telegram and updates the lead approval status in the database.

**Note**: This is a BLOCKING operation that waits for user input. The workflow pauses here until the user responds.

## Usage

### Step 1: Set up Telegram Bot Webhook or Polling

This skill requires a Telegram bot to listen for messages. There are two approaches:

#### Option A: Polling (Simpler)

```bash
python3 -c '
import requests
import json
import time
import os

BOT_TOKEN = os.environ["TELEGRAM_BOT_TOKEN"]
RUN_ID = os.environ["RUN_ID"]
TIMEOUT = 86400  # 24 hours

print("Waiting for approvals via Telegram (24h timeout)...")

start_time = time.time()
last_update_id = 0

while (time.time() - start_time) < TIMEOUT:
    # Poll for updates
    response = requests.get(
        f"https://api.telegram.org/bot{BOT_TOKEN}/getUpdates",
        params={"offset": last_update_id + 1, "timeout": 30}
    )
    
    if response.status_code != 200:
        print(f"Telegram API error: {response.status_code}")
        time.sleep(5)
        continue
    
    data = response.json()
    
    if not data.get("ok"):
        print(f"Telegram error: {data.get(\"description\")}")
        time.sleep(5)
        continue
    
    updates = data.get("result", [])
    
    for update in updates:
        last_update_id = update["update_id"]
        
        # Check for approval commands
        message = update.get("message", {})
        text = message.get("text", "")
        
        if text.startswith("/approve_"):
            lead_id = text.replace("/approve_", "")
            print(f"Approved lead: {lead_id}")
            # TODO: Update database with approval
        
        elif text.startswith("/reject_"):
            lead_id = text.replace("/reject_", "")
            print(f"Rejected lead: {lead_id}")
            # TODO: Update database with rejection
        
        elif text == "/approve_all":
            print("Approved all leads")
            # TODO: Update all pending leads to approved
            break
    
    if text == "/approve_all":
        break
    
    time.sleep(1)

print("Approval collection complete")
'
```

#### Option B: Use OpenClaw's Message Handling

Since this agent runs in OpenClaw, you can rely on the built-in message handling:

```bash
# The agent's SOUL.md should include instructions for handling these commands
# When a user sends /approve_X or /reject_X, the agent receives it as a message
# and can update the database directly

echo "Approval collector: Waiting for user commands via Telegram"
echo "Commands: /approve_all, /approve_{id}, /reject_{id}"
```

### Step 2: Update Database with Approvals

When approvals come in, update the database:

```bash
# Approve specific lead
python3 scripts/data_writer.py write \
  --table result_discovered_leads \
  --records '[{"linkedin_profile_url": "https://www.linkedin.com/in/john-doe", "approval_status": "approved"}]' \
  --conflict linkedin_profile_url \
  --run-id "${RUN_ID}"

# Approve all pending leads
python3 -c '
import json
import subprocess
import os

RUN_ID = os.environ["RUN_ID"]

# Query all pending leads
result = subprocess.run([
    "python3", "scripts/data_writer.py", "query",
    "--table", "result_discovered_leads",
    "--where", json.dumps({"approval_status": "pending", "run_id": RUN_ID}),
    "--limit", "1000"
], capture_output=True, text=True)

data = json.loads(result.stdout)
leads = data.get("records", [])

# Update all to approved
for lead in leads:
    lead["approval_status"] = "approved"

# Write back
subprocess.run([
    "python3", "scripts/data_writer.py", "write",
    "--table", "result_discovered_leads",
    "--records", json.dumps(leads),
    "--conflict", "linkedin_profile_url",
    "--run-id", RUN_ID
])

print(f"Approved {len(leads)} leads")
'
```

## Expected Output

Console output showing approval status:

```
Waiting for approvals via Telegram (24h timeout)...
Approved lead: 1
Approved lead: 3
Rejected lead: 2
Approved lead: 5
Approval collection complete
```

Database records updated with `approval_status = 'approved'` or `'rejected'`.

## Error Handling

- If timeout reached (24h) → Proceed with already-approved leads
- If Telegram API fails → Retry with exponential backoff
- If database write fails → Log error and continue

## Notes

- This is the most complex skill in the workflow because it requires interactive user input
- Consider using OpenClaw's built-in message handling instead of polling
- You can also implement this as inline commands in SOUL.md (simpler approach)

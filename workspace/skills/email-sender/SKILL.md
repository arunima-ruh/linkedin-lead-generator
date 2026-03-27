---
name: email-sender
version: 1.0.0
description: "Sends composed emails to approved leads via SMTP"
user-invocable: false
metadata:
  openclaw:
    requires:
      bins: [python3]
      env: [SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASSWORD, FROM_EMAIL, RUN_ID]
    primaryEnv: SMTP_HOST
---

# Email Sender

Sends personalized outreach emails via SMTP and logs the results to the database.

## Usage

```bash
python3 -c '
import json
import smtplib
import os
import sys
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from datetime import datetime, timezone

# Load SMTP config
smtp_host = os.environ["SMTP_HOST"]
smtp_port = int(os.environ["SMTP_PORT"])
smtp_user = os.environ["SMTP_USER"]
smtp_pass = os.environ["SMTP_PASSWORD"]
from_email = os.environ["FROM_EMAIL"]

# Load emails to send
with open("/tmp/emails_to_send.json") as f:
    emails = json.load(f)

if not emails:
    print("No emails to send")
    sys.exit(0)

print(f"Sending {len(emails)} emails via {smtp_host}:{smtp_port}...")

outreach_records = []

# Connect to SMTP server
try:
    server = smtplib.SMTP(smtp_host, smtp_port)
    server.starttls()
    server.login(smtp_user, smtp_pass)
except Exception as e:
    print(f"SMTP connection failed: {e}")
    sys.exit(1)

# Send emails
sent_count = 0
failed_count = 0

for email_data in emails:
    try:
        # Create message
        msg = MIMEMultipart()
        msg["From"] = from_email
        msg["To"] = email_data["to"]
        msg["Subject"] = email_data["subject"]
        msg.attach(MIMEText(email_data["body"], "plain"))
        
        # Send
        server.send_message(msg)
        
        # Log success
        outreach_records.append({
            "linkedin_profile_url": email_data["linkedin_profile_url"],
            "email": email_data["to"],
            "message_subject": email_data["subject"],
            "message_body": email_data["body"],
            "status": "sent",
            "sent_at": datetime.now(timezone.utc).isoformat()
        })
        
        sent_count += 1
        print(f"✓ Sent to {email_data[\"to\"]}")
        
    except Exception as e:
        # Log failure
        outreach_records.append({
            "linkedin_profile_url": email_data["linkedin_profile_url"],
            "email": email_data["to"],
            "message_subject": email_data["subject"],
            "message_body": email_data["body"],
            "status": "failed",
            "sent_at": datetime.now(timezone.utc).isoformat(),
            "error_message": str(e)
        })
        
        failed_count += 1
        print(f"✗ Failed to send to {email_data[\"to\"]}: {e}")

server.quit()

# Save outreach history
with open("/tmp/outreach_history.json", "w") as f:
    json.dump(outreach_records, f, indent=2)

print(f"\nSummary: {sent_count} sent, {failed_count} failed")

# Exit with error if all failed
if sent_count == 0 and failed_count > 0:
    sys.exit(1)
'
```

## Expected Output

Console output:

```
Sending 15 emails via smtp.gmail.com:587...
✓ Sent to john@acme.com
✓ Sent to sarah@tech.co
✗ Failed to send to invalid@example.com: Invalid address
✓ Sent to mike@startup.io
...

Summary: 13 sent, 2 failed
```

`/tmp/outreach_history.json`:

```json
[
  {
    "linkedin_profile_url": "https://www.linkedin.com/in/john-doe",
    "email": "john@acme.com",
    "message_subject": "Quick question about Acme Corp",
    "message_body": "Hi John,\n\n...",
    "status": "sent",
    "sent_at": "2024-03-27T10:45:00Z"
  },
  {
    "linkedin_profile_url": "https://www.linkedin.com/in/invalid",
    "email": "invalid@example.com",
    "message_subject": "...",
    "message_body": "...",
    "status": "failed",
    "sent_at": "2024-03-27T10:45:05Z",
    "error_message": "SMTP error: Invalid address"
  }
]
```

## Error Handling

- If SMTP connection fails → exit immediately with error
- If individual email fails → log as "failed", continue with others
- If all emails fail → exit with error code
- If no emails to send → exit successfully with message

## SMTP Provider Notes

### Gmail
- Use App Password (not your regular password)
- Enable "Less secure app access" or use OAuth2
- SMTP: `smtp.gmail.com:587`

### SendGrid
- Use API key as password
- SMTP: `smtp.sendgrid.net:587`

### AWS SES
- Use SMTP credentials from SES console
- SMTP: `email-smtp.us-east-1.amazonaws.com:587`

## Rate Limiting

To avoid spam filters and rate limits:

```bash
# Add delay between emails (2 seconds)
import time
time.sleep(2)
```

Insert this after `server.send_message(msg)` in the script above.

## Testing

Test your SMTP config before sending to real leads:

```bash
# Send test email to yourself
export FROM_EMAIL="your@email.com"
export SMTP_HOST="smtp.gmail.com"
export SMTP_PORT="587"
export SMTP_USER="your@email.com"
export SMTP_PASSWORD="your_app_password"

python3 -c '
import smtplib
from email.mime.text import MIMEText
import os

msg = MIMEText("Test email from LinkedIn Lead Generator")
msg["Subject"] = "Test Email"
msg["From"] = os.environ["FROM_EMAIL"]
msg["To"] = os.environ["FROM_EMAIL"]

server = smtplib.SMTP(os.environ["SMTP_HOST"], int(os.environ["SMTP_PORT"]))
server.starttls()
server.login(os.environ["SMTP_USER"], os.environ["SMTP_PASSWORD"])
server.send_message(msg)
server.quit()

print("Test email sent!")
'
```

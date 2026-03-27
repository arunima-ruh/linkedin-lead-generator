---
name: email-composer
version: 1.0.0
description: "Generates personalized greeting emails using product info template and lead profile data"
user-invocable: false
metadata:
  openclaw:
    requires:
      bins: [python3]
      env: [EMAIL_TEMPLATE_PATH, RUN_ID]
---

# Email Composer

Generates personalized outreach emails by filling in an email template with lead-specific data.

## Usage

### Step 1: Load Approved Leads

```bash
python3 -c '
import json
import subprocess
import os

RUN_ID = os.environ["RUN_ID"]

# Query approved leads
result = subprocess.run([
    "python3", "scripts/data_writer.py", "query",
    "--table", "result_discovered_leads",
    "--where", json.dumps({"approval_status": "approved", "run_id": RUN_ID}),
    "--limit", "1000"
], capture_output=True, text=True)

data = json.loads(result.stdout)
leads = data.get("records", [])

with open("/tmp/approved_leads.json", "w") as f:
    json.dump(leads, f)

print(f"Loaded {len(leads)} approved leads")
'
```

### Step 2: Load Email Template

```bash
cat "${EMAIL_TEMPLATE_PATH:-workspace/config/email-template.txt}"
```

Expected template format:

```
Hi $name,

I came across your profile and noticed you're the $job_title at $company.

I'm reaching out because we work with companies in $location helping them [your value proposition].

Would you be open to a quick 15-minute call next week?

Best regards,
[Your Name]
[Your Title]
[Your Company]
```

### Step 3: Compose Personalized Emails

```bash
python3 -c '
import json
from string import Template
import os

# Load template
template_path = os.environ.get("EMAIL_TEMPLATE_PATH", "workspace/config/email-template.txt")
with open(template_path) as f:
    template = Template(f.read())

# Load approved leads
with open("/tmp/approved_leads.json") as f:
    leads = json.load(f)

emails = []

for lead in leads:
    # Extract first name
    first_name = lead["full_name"].split()[0] if lead["full_name"] else "there"
    
    # Fill template
    try:
        body = template.substitute(
            name=first_name,
            job_title=lead.get("job_title", "your role"),
            company=lead.get("company_name", "your company"),
            location=lead.get("location", "your region")
        )
    except KeyError as e:
        print(f"Warning: Template missing placeholder {e} for lead {lead[\"full_name\"]}")
        continue
    
    # Generate subject line
    subject = f"Quick question about {lead.get(\"company_name\", \"your company\")}"
    
    # Validate email exists
    if not lead.get("email"):
        print(f"Warning: No email for lead {lead[\"full_name\"]}")
        continue
    
    emails.append({
        "to": lead["email"],
        "subject": subject,
        "body": body,
        "linkedin_profile_url": lead["linkedin_profile_url"]
    })

# Save composed emails
with open("/tmp/emails_to_send.json", "w") as f:
    json.dump(emails, f, indent=2)

print(f"Composed {len(emails)} personalized emails")

# Show sample
if emails:
    print("\nSample email:")
    print(f"To: {emails[0][\"to\"]}")
    print(f"Subject: {emails[0][\"subject\"]}")
    print(f"Body:\n{emails[0][\"body\"][:200]}...")
'
```

## Expected Output

`/tmp/emails_to_send.json` containing composed emails:

```json
[
  {
    "to": "john@acme.com",
    "subject": "Quick question about Acme Corp",
    "body": "Hi John,\n\nI came across your profile and noticed you're the VP of Sales at Acme Corp.\n\nI'm reaching out because...",
    "linkedin_profile_url": "https://www.linkedin.com/in/john-doe"
  }
]
```

Console output:

```
Composed 15 personalized emails

Sample email:
To: john@acme.com
Subject: Quick question about Acme Corp
Body:
Hi John,

I came across your profile and noticed you're the VP of Sales at Acme Corp.

I'm reaching out because...
```

## Error Handling

- If template file missing → exit with error
- If lead missing required field → skip that lead, continue with others
- If no approved leads have emails → return empty list (not an error)

## Notes

- Template uses Python `string.Template` syntax: `$variable` or `${variable}`
- Personalization is basic — for advanced personalization, integrate an AI model
- Always validate email addresses before sending

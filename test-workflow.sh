#!/bin/bash
# test-workflow.sh
# Manually test the linkedin-lead-generator workflow step-by-step
# This simulates what the OpenClaw agent will do when triggered

set -e

echo "🧪 Testing linkedin-lead-generator Workflow..."
echo ""

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Generate RUN_ID
export RUN_ID=$(uuidgen 2>/dev/null || python3 -c "import uuid; print(uuid.uuid4())")
echo -e "${BLUE}ℹ${NC} Generated RUN_ID: $RUN_ID"
echo ""

# Check env vars
echo "=== Checking Environment ==="
REQUIRED_VARS=(PG_CONNECTION_STRING ORG_ID AGENT_ID PHANTOMBUSTER_API_KEY SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASSWORD FROM_EMAIL TELEGRAM_BOT_TOKEN TELEGRAM_CHAT_ID)
MISSING=0

for var in "${REQUIRED_VARS[@]}"; do
    if [ -z "${!var}" ]; then
        echo -e "${RED}✗${NC} $var is NOT set"
        MISSING=1
    else
        echo -e "${GREEN}✓${NC} $var is set"
    fi
done

if [ $MISSING -eq 1 ]; then
    echo ""
    echo -e "${RED}❌ Missing required environment variables${NC}"
    echo "Please set them in your shell or source .env file"
    exit 1
fi

echo ""
echo "=== Step 1: Provision Database Schema ==="
python3 scripts/data_writer.py provision
echo -e "${GREEN}✓${NC} Schema provisioned"

echo ""
echo "=== Step 2: Load ICP Configuration ==="
export ICP_CONFIG_PATH="${ICP_CONFIG_PATH:-workspace/config/icp-config.yml}"
if [ -f "$ICP_CONFIG_PATH" ]; then
    echo "ICP Config loaded from: $ICP_CONFIG_PATH"
    cat "$ICP_CONFIG_PATH"
    echo -e "${GREEN}✓${NC} ICP config loaded"
else
    echo -e "${RED}✗${NC} ICP config not found at $ICP_CONFIG_PATH"
    echo "Please create it using the example format in README.md"
    exit 1
fi

echo ""
echo "=== Step 3: Search LinkedIn (Simulated) ==="
echo -e "${YELLOW}⚠${NC} This test uses mock data instead of calling PhantomBuster API"
echo "Creating mock leads in /tmp/linkedin_leads.json..."

cat > /tmp/linkedin_leads.json <<'EOF'
[
  {
    "profileUrl": "https://www.linkedin.com/in/test-user-1",
    "fullName": "John Doe",
    "jobTitle": "VP of Sales",
    "company": "Acme Corp",
    "companySize": "201-500",
    "industry": "SaaS",
    "location": "San Francisco, CA",
    "headline": "Building B2B enterprise sales teams",
    "summary": "Experienced SaaS sales leader...",
    "email": "john@example.com"
  },
  {
    "profileUrl": "https://www.linkedin.com/in/test-user-2",
    "fullName": "Sarah Smith",
    "jobTitle": "Director of Business Development",
    "company": "Tech Startup",
    "companySize": "51-200",
    "industry": "Technology",
    "location": "New York, NY",
    "headline": "Driving growth in enterprise software",
    "summary": "Focused on B2B sales...",
    "email": "sarah@example.com"
  }
]
EOF

echo -e "${GREEN}✓${NC} Mock leads created (2 profiles)"

echo ""
echo "=== Step 4: Score and Match Leads ==="
python3 -c '
import json
import sys
import yaml
from datetime import datetime, timezone

# Load ICP config
with open("'"${ICP_CONFIG_PATH}"'") as f:
    icp = yaml.safe_load(f)

# Load discovered leads
with open("/tmp/linkedin_leads.json") as f:
    leads = json.load(f)

scored_leads = []

for lead in leads:
    score = 0
    reasons = []
    
    # Job title match (30 points)
    job_title = lead.get("jobTitle", "").lower()
    if any(title.lower() in job_title for title in icp.get("target_job_titles", [])):
        score += 30
        reasons.append("Job title matches ICP")
    
    # Industry match (25 points)
    industry = lead.get("industry", "").lower()
    if any(ind.lower() in industry for ind in icp.get("target_industries", [])):
        score += 25
        reasons.append("Industry matches ICP")
    
    # Company size match (20 points)
    company_size = lead.get("companySize", "")
    if company_size in icp.get("company_size_range", []):
        score += 20
        reasons.append("Company size in target range")
    
    # Location match (15 points)
    location = lead.get("location", "").lower()
    if any(loc.lower() in location for loc in icp.get("target_locations", [])):
        score += 15
        reasons.append("Location matches")
    
    # Keywords/signals (10 points)
    profile_text = (
        lead.get("headline", "") + " " + 
        lead.get("summary", "")
    ).lower()
    
    matched_keywords = [kw for kw in icp.get("keywords", []) if kw.lower() in profile_text]
    if matched_keywords:
        score += 10
        reasons.append(f"Profile mentions: {', '.join(matched_keywords[:3])}")
    
    scored_leads.append({
        "linkedin_profile_url": lead.get("profileUrl", ""),
        "full_name": lead.get("fullName", "Unknown"),
        "job_title": lead.get("jobTitle"),
        "company_name": lead.get("company"),
        "company_size": lead.get("companySize"),
        "industry": lead.get("industry"),
        "location": lead.get("location"),
        "email": lead.get("email"),
        "match_score": float(score),
        "match_reasons": "; ".join(reasons) if reasons else "No clear match",
        "approval_status": "pending",
        "discovered_at": datetime.now(timezone.utc).isoformat(),
        "profile_data_json": lead
    })

# Filter to qualified leads only (score >= 50)
qualified_leads = [l for l in scored_leads if l["match_score"] >= 50]

# Sort by score descending
qualified_leads.sort(key=lambda x: x["match_score"], reverse=True)

with open("/tmp/scored_leads.json", "w") as f:
    json.dump(qualified_leads, f, indent=2)

print(json.dumps({
    "total_discovered": len(leads),
    "total_qualified": len(qualified_leads),
    "threshold": 50
}, indent=2))
'

echo -e "${GREEN}✓${NC} Leads scored"

echo ""
echo "=== Step 5: Write Leads to Database ==="
python3 scripts/data_writer.py write \
  --table result_discovered_leads \
  --records "$(cat /tmp/scored_leads.json)" \
  --conflict linkedin_profile_url \
  --run-id "${RUN_ID}"
echo -e "${GREEN}✓${NC} Leads written to database"

echo ""
echo "=== Step 6: Simulate User Approvals ==="
echo -e "${YELLOW}⚠${NC} In production, this step waits for Telegram approval"
echo "For testing, auto-approving all qualified leads..."

# Auto-approve all leads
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

echo -e "${GREEN}✓${NC} Leads approved"

echo ""
echo "=== Step 7: Compose Emails (Simulated) ==="
echo -e "${YELLOW}⚠${NC} Email composition requires email-template.txt"
echo "Creating mock emails..."

cat > /tmp/emails_to_send.json <<EOF
[
  {
    "to": "john@example.com",
    "subject": "Quick question about Acme Corp",
    "body": "Hi John,\n\nI came across your profile and noticed you're the VP of Sales at Acme Corp.\n\nTest email from linkedin-lead-generator.\n\nBest regards",
    "linkedin_profile_url": "https://www.linkedin.com/in/test-user-1"
  }
]
EOF

echo -e "${GREEN}✓${NC} Mock emails composed"

echo ""
echo "=== Step 8: Send Emails (SKIPPED) ==="
echo -e "${YELLOW}⚠${NC} Email sending is SKIPPED in test mode to avoid sending real emails"
echo "Creating mock outreach history..."

cat > /tmp/outreach_history.json <<EOF
[
  {
    "linkedin_profile_url": "https://www.linkedin.com/in/test-user-1",
    "email": "john@example.com",
    "message_subject": "Quick question about Acme Corp",
    "message_body": "Hi John,...",
    "status": "sent",
    "sent_at": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  }
]
EOF

echo -e "${GREEN}✓${NC} Mock outreach history created"

echo ""
echo "=== Step 9: Write Outreach History ==="
python3 scripts/data_writer.py write \
  --table result_outreach_history \
  --records "$(cat /tmp/outreach_history.json)" \
  --conflict "" \
  --run-id "${RUN_ID}"
echo -e "${GREEN}✓${NC} Outreach history written"

echo ""
echo "=== Step 10: Aggregate Statistics ==="
python3 -c '
import json
import subprocess
import os
import yaml
from datetime import datetime, timezone

RUN_ID = os.environ["RUN_ID"]

# Load ICP config
with open("'"${ICP_CONFIG_PATH}"'") as f:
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

stats = {
    "icp_config_json": icp_config,
    "leads_discovered": leads_discovered,
    "leads_approved": leads_approved,
    "leads_rejected": leads_rejected,
    "emails_sent": emails_sent,
    "trigger_type": "manual"
}

# Save as single-item array
with open("/tmp/run_stats.json", "w") as f:
    json.dump([stats], f, indent=2)

print(json.dumps(stats, indent=2))
'

echo ""
echo "=== Step 11: Write Run Statistics ==="
python3 scripts/data_writer.py write \
  --table result_run_stats \
  --records "$(cat /tmp/run_stats.json)" \
  --conflict "" \
  --run-id "${RUN_ID}"
echo -e "${GREEN}✓${NC} Run statistics written"

echo ""
echo -e "${GREEN}✅ Workflow test complete!${NC}"
echo ""
echo "Summary:"
echo "- RUN_ID: $RUN_ID"
echo "- Check database tables: result_discovered_leads, result_outreach_history, result_run_stats"
echo ""
echo "Note: This is a simplified test of the data pipeline."
echo "The full workflow in production will:"
echo "  1. Call PhantomBuster API for real LinkedIn data"
echo "  2. Wait for user approval via Telegram"
echo "  3. Send actual emails via SMTP"
echo "  4. Send summary notification to Telegram"

---
name: lead-scorer
version: 1.0.0
description: "Scores each discovered lead against ICP criteria (0-100) and generates match reasoning"
user-invocable: false
metadata:
  openclaw:
    requires:
      bins: [python3]
      env: [ICP_CONFIG_PATH]
---

# Lead Scorer & Matcher

Analyzes each discovered lead and assigns a match score (0-100) based on how well they fit your ICP criteria.

## Scoring Algorithm

| Criteria | Points | Description |
|----------|--------|-------------|
| Job title match | 30 | Lead's title contains one of your target titles |
| Industry match | 25 | Lead's industry matches your target industries |
| Company size | 20 | Company size falls in your target range |
| Location match | 15 | Lead's location matches your target regions |
| Keywords | 10 | Profile contains target keywords |

**Threshold**: Leads scoring ≥50 are considered "qualified"

## Usage

```bash
python3 -c '
import json
import sys
import yaml
from datetime import datetime, timezone

# Load ICP config
with open("'"${ICP_CONFIG_PATH:-workspace/config/icp-config.yml}"'") as f:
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
```

## Expected Output

`/tmp/scored_leads.json` containing qualified leads:

```json
[
  {
    "linkedin_profile_url": "https://www.linkedin.com/in/john-doe",
    "full_name": "John Doe",
    "job_title": "VP of Sales",
    "company_name": "Acme Corp",
    "company_size": "201-500",
    "industry": "SaaS",
    "location": "San Francisco, CA",
    "email": "john@acme.com",
    "match_score": 90.0,
    "match_reasons": "Job title matches ICP; Industry matches ICP; Company size in target range; Location matches; Profile mentions: B2B, enterprise, SaaS",
    "approval_status": "pending",
    "discovered_at": "2024-03-27T10:30:00Z",
    "profile_data_json": {...}
  }
]
```

Console output:

```json
{
  "total_discovered": 50,
  "total_qualified": 23,
  "threshold": 50
}
```

## Error Handling

- If ICP config missing → exit with error
- If leads file empty → return empty qualified list (not an error)
- If YAML parsing fails → show clear error message

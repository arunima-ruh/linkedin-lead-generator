---
name: linkedin-lead-finder
version: 1.0.0
description: "Searches LinkedIn for leads matching ICP criteria using PhantomBuster API"
user-invocable: false
metadata:
  openclaw:
    requires:
      bins: [curl, jq, sleep]
      env: [PHANTOMBUSTER_API_KEY, PHANTOMBUSTER_AGENT_ID]
    primaryEnv: PHANTOMBUSTER_API_KEY
---

# LinkedIn Lead Finder

Searches LinkedIn for profiles matching your ICP criteria using the PhantomBuster LinkedIn Search Export API.

**Prerequisites**: You need a PhantomBuster account with a LinkedIn Search Export agent configured.

## Usage

### Step 1: Build LinkedIn Search URL

Based on the ICP config, construct a LinkedIn search URL:

```bash
# Example: Search for "VP of Sales" in "SaaS" industry in "United States"
SEARCH_URL="https://www.linkedin.com/search/results/people/?keywords=VP%20of%20Sales&industry=Software&location=United%20States"
```

### Step 2: Launch PhantomBuster Agent

```bash
curl -X POST https://api.phantombuster.com/api/v2/agents/launch \
  -H "X-Phantombuster-Key: ${PHANTOMBUSTER_API_KEY}" \
  -H "Content-Type: application/json" \
  -d '{
    "id": "'${PHANTOMBUSTER_AGENT_ID}'",
    "argument": {
      "searches": ["'${SEARCH_URL}'"],
      "numberOfProfiles": 50
    }
  }' > /tmp/phantombuster_launch.json

CONTAINER_ID=$(jq -r '.containerId' /tmp/phantombuster_launch.json)
echo "Launched PhantomBuster job: ${CONTAINER_ID}"
```

### Step 3: Wait for Completion

```bash
# PhantomBuster takes ~30-60 seconds to scrape profiles
sleep 60
```

### Step 4: Fetch Results

```bash
curl -X GET "https://api.phantombuster.com/api/v2/containers/fetch-result-object?id=${CONTAINER_ID}" \
  -H "X-Phantombuster-Key: ${PHANTOMBUSTER_API_KEY}" \
  > /tmp/linkedin_leads.json

# Validate results
LEAD_COUNT=$(jq '. | length' /tmp/linkedin_leads.json)
echo "Discovered ${LEAD_COUNT} leads"
```

## Expected Output

A JSON array of lead profiles:

```json
[
  {
    "profileUrl": "https://www.linkedin.com/in/john-doe",
    "fullName": "John Doe",
    "jobTitle": "VP of Sales",
    "company": "Acme Corp",
    "companySize": "201-500",
    "industry": "SaaS",
    "location": "San Francisco, CA",
    "headline": "Building enterprise sales teams",
    "summary": "Experienced B2B sales leader...",
    "email": "john@acme.com"
  }
]
```

## Error Handling

- If PhantomBuster API returns error → retry once after 10 seconds
- If no leads found → return empty array (not an error)
- If rate limit hit → wait and retry
- If authentication fails → exit with clear error message

## Alternative: LinkedIn Sales Navigator API

If you have access to LinkedIn Sales Navigator API, you can use that instead:

```bash
curl -X GET "https://api.linkedin.com/v2/salesNavigatorLeads?q=search&keywords=VP%20of%20Sales" \
  -H "Authorization: Bearer ${LINKEDIN_API_KEY}" \
  > /tmp/linkedin_leads.json
```

## Notes

- PhantomBuster respects LinkedIn rate limits (50 profile views/day for free accounts)
- For best results, use specific search URLs targeting your ICP
- Email discovery requires additional tools (Hunter.io, Clearbit) — PhantomBuster may not find all emails

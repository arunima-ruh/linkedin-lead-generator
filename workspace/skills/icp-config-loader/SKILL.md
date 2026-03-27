---
name: icp-config-loader
version: 1.0.0
description: "Loads ideal customer profile from config file or Telegram message input"
user-invocable: false
metadata:
  openclaw:
    requires:
      bins: [cat, test]
      env: [ICP_CONFIG_PATH]
---

# ICP Config Loader

Loads the Ideal Customer Profile (ICP) configuration from a YAML file. This config defines what types of leads to search for on LinkedIn.

## Usage

### Load ICP Config

```bash
if [ -f "${ICP_CONFIG_PATH:-workspace/config/icp-config.yml}" ]; then
  cat "${ICP_CONFIG_PATH:-workspace/config/icp-config.yml}"
else
  echo "ERROR: ICP config not found at ${ICP_CONFIG_PATH}"
  exit 1
fi
```

## Expected Output

A YAML file containing:

```yaml
target_job_titles:
  - "VP of Sales"
  - "Director of Business Development"

target_industries:
  - "SaaS"
  - "Technology"

company_size_range:
  - "51-200"
  - "201-500"

target_locations:
  - "United States"
  - "United Kingdom"

keywords:
  - "B2B"
  - "enterprise sales"
```

## Error Handling

- If file not found → exit with error
- If YAML is malformed → show parsing error

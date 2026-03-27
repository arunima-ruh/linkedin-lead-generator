#!/bin/bash
# check-environment.sh
# Validates that all required dependencies are installed for linkedin-lead-generator

set -e

echo "🔍 Checking linkedin-lead-generator Environment..."
echo ""

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

ERRORS=0

# Check required binaries
echo "=== Checking Required Binaries ==="

check_binary() {
    local cmd=$1
    local install_hint=$2
    if command -v "$cmd" &> /dev/null; then
        echo -e "${GREEN}✓${NC} $cmd is installed"
    else
        echo -e "${RED}✗${NC} $cmd is NOT installed"
        echo "  Install: $install_hint"
        ERRORS=$((ERRORS + 1))
    fi
}

check_binary "python3" "apt install python3 (Debian/Ubuntu) or brew install python3 (macOS)"
check_binary "curl" "apt install curl (Debian/Ubuntu) or brew install curl (macOS)"
check_binary "jq" "apt install jq (Debian/Ubuntu) or brew install jq (macOS)"

echo ""
echo "=== Checking Environment Variables ==="

check_env() {
    local var=$1
    if [ -z "${!var}" ]; then
        echo -e "${RED}✗${NC} $var is NOT set"
        ERRORS=$((ERRORS + 1))
    else
        # Mask sensitive values
        if [[ $var == *"KEY"* ]] || [[ $var == *"TOKEN"* ]] || [[ $var == *"PASSWORD"* ]]; then
            echo -e "${GREEN}✓${NC} $var is set (value: ${!var:0:8}...)"
        else
            echo -e "${GREEN}✓${NC} $var is set (value: ${!var})"
        fi
    fi
}

check_env "PG_CONNECTION_STRING"
check_env "ORG_ID"
check_env "AGENT_ID"
check_env "PHANTOMBUSTER_API_KEY"
check_env "SMTP_HOST"
check_env "SMTP_PORT"
check_env "SMTP_USER"
check_env "SMTP_PASSWORD"
check_env "FROM_EMAIL"
check_env "TELEGRAM_BOT_TOKEN"
check_env "TELEGRAM_CHAT_ID"

echo ""
echo "=== Checking Python Dependencies ==="

if python3 -c "import psycopg2" 2>/dev/null; then
    echo -e "${GREEN}✓${NC} psycopg2-binary is installed"
else
    echo -e "${RED}✗${NC} psycopg2-binary is NOT installed"
    echo "  Install: pip install psycopg2-binary"
    ERRORS=$((ERRORS + 1))
fi

if python3 -c "import yaml" 2>/dev/null; then
    echo -e "${GREEN}✓${NC} pyyaml is installed"
else
    echo -e "${RED}✗${NC} pyyaml is NOT installed"
    echo "  Install: pip install pyyaml"
    ERRORS=$((ERRORS + 1))
fi

if python3 -c "import requests" 2>/dev/null; then
    echo -e "${GREEN}✓${NC} requests is installed"
else
    echo -e "${RED}✗${NC} requests is NOT installed"
    echo "  Install: pip install requests"
    ERRORS=$((ERRORS + 1))
fi

echo ""
echo "=== Checking OpenClaw Installation ==="

if command -v openclaw &> /dev/null; then
    echo -e "${GREEN}✓${NC} openclaw CLI is installed"
    OPENCLAW_VERSION=$(openclaw --version 2>&1 | head -1 || echo "unknown")
    echo "  Version: $OPENCLAW_VERSION"
else
    echo -e "${YELLOW}⚠${NC} openclaw CLI not found in PATH"
    echo "  This is expected if running inside OpenClaw instance"
fi

echo ""
echo "=== Checking Database Connection ==="

if [ -n "$PG_CONNECTION_STRING" ]; then
    if python3 -c "import psycopg2; psycopg2.connect('$PG_CONNECTION_STRING').close()" 2>/dev/null; then
        echo -e "${GREEN}✓${NC} PostgreSQL connection successful"
    else
        echo -e "${RED}✗${NC} PostgreSQL connection FAILED"
        echo "  Check PG_CONNECTION_STRING and network access"
        ERRORS=$((ERRORS + 1))
    fi
else
    echo -e "${YELLOW}⚠${NC} PG_CONNECTION_STRING not set, skipping connection test"
fi

echo ""
echo "=== Checking PhantomBuster API ==="

if [ -n "$PHANTOMBUSTER_API_KEY" ]; then
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "https://api.phantombuster.com/api/v2/user" -H "X-Phantombuster-Key: $PHANTOMBUSTER_API_KEY" 2>/dev/null || echo "000")
    if [ "$HTTP_CODE" = "200" ]; then
        echo -e "${GREEN}✓${NC} PhantomBuster API is reachable and key is valid"
    else
        echo -e "${RED}✗${NC} PhantomBuster API check failed (HTTP $HTTP_CODE)"
        echo "  Verify PHANTOMBUSTER_API_KEY"
        ERRORS=$((ERRORS + 1))
    fi
else
    echo -e "${YELLOW}⚠${NC} PHANTOMBUSTER_API_KEY not set, skipping API check"
fi

echo ""
echo "=== Checking SMTP Connection ==="

if [ -n "$SMTP_HOST" ] && [ -n "$SMTP_PORT" ]; then
    if timeout 5 bash -c "echo -n > /dev/tcp/$SMTP_HOST/$SMTP_PORT" 2>/dev/null; then
        echo -e "${GREEN}✓${NC} SMTP server is reachable at $SMTP_HOST:$SMTP_PORT"
    else
        echo -e "${RED}✗${NC} SMTP server is NOT reachable at $SMTP_HOST:$SMTP_PORT"
        echo "  Check firewall, network, and SMTP credentials"
        ERRORS=$((ERRORS + 1))
    fi
else
    echo -e "${YELLOW}⚠${NC} SMTP_HOST or SMTP_PORT not set, skipping connection test"
fi

echo ""
echo "=== Summary ==="

if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}✅ All checks passed!${NC}"
    echo ""
    echo "Your environment is ready for linkedin-lead-generator."
    exit 0
else
    echo -e "${RED}❌ $ERRORS check(s) failed${NC}"
    echo ""
    echo "Please fix the issues above before deploying."
    exit 1
fi

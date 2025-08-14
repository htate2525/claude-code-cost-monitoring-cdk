#!/bin/bash

# Verify Cost Monitoring Setup for Claude Code
# Usage: ./scripts/verify-cost-monitoring.sh [username] [aws-profile] [region]

set -e

# Default values
DEFAULT_REGION="us-west-2"
DEFAULT_PROFILE=""

# Parse arguments
USERNAME=${1:-$(whoami)}
AWS_PROFILE=${2:-$DEFAULT_PROFILE}
REGION=${3:-$DEFAULT_REGION}

echo "=== CLAUDE CODE COST MONITORING VERIFICATION ==="
echo ""
echo "🔍 Checking cost monitoring setup for user: $USERNAME"
echo "📍 Region: $REGION"
echo "👤 AWS Profile: ${AWS_PROFILE:-"default"}"
echo ""

# Set profile flag
PROFILE_FLAG=""
if [ ! -z "$AWS_PROFILE" ]; then
    PROFILE_FLAG="--profile $AWS_PROFILE"
fi

echo "1️⃣ Checking application inference profiles..."
echo ""

# Check if user has an application inference profile
# Accept either a bare username (e.g. "alice") or a full profile name
# (e.g. "claude-sonnet4-alice") without double-prefixing
if [[ "$USERNAME" =~ ^claude-sonnet4- ]]; then
    PROFILE_NAME="$USERNAME"
else
    PROFILE_NAME="claude-sonnet4-${USERNAME}"
fi
PROFILES=$(aws bedrock list-inference-profiles \
    --region $REGION $PROFILE_FLAG \
    --type-equals APPLICATION \
    --query "inferenceProfileSummaries[?inferenceProfileName=='${PROFILE_NAME}']" \
    --output json 2>/dev/null || echo "[]")

if [ "$PROFILES" = "[]" ]; then
    echo "❌ No application inference profile found for user: $USERNAME"
    echo "   Expected profile name: $PROFILE_NAME"
    echo ""
    echo "💡 To create one, run:"
echo "   ./scripts/deploy-for-user.sh $USERNAME"
    exit 1
else
    APP_ARN=$(echo $PROFILES | jq -r '.[0].inferenceProfileArn')
    STATUS=$(echo $PROFILES | jq -r '.[0].status')
    echo "✅ Application inference profile found:"
    echo "   Name: $PROFILE_NAME"
    echo "   ARN: $APP_ARN"
    echo "   Status: $STATUS"
fi

echo ""
echo "2️⃣ Checking cost allocation tags..."
echo ""

# Check tags
TAGS=$(aws bedrock list-tags-for-resource \
    --region $REGION $PROFILE_FLAG \
    --resource-arn $APP_ARN \
    --query 'tags' --output json 2>/dev/null || echo "[]")

OWNER_TAG=$(echo $TAGS | jq -r '.[] | select(.key=="Owner") | .value' 2>/dev/null || echo "")
APP_TAG=$(echo $TAGS | jq -r '.[] | select(.key=="App") | .value' 2>/dev/null || echo "")

if [ -z "$OWNER_TAG" ] || [ -z "$APP_TAG" ]; then
    echo "❌ Missing required cost allocation tags"
    echo "   Owner tag: ${OWNER_TAG:-"MISSING"}"
    echo "   App tag: ${APP_TAG:-"MISSING"}"
    exit 1
else
    echo "✅ Cost allocation tags found:"
    echo "   Owner: $OWNER_TAG"
    echo "   App: $APP_TAG"
fi

echo ""
echo "3️⃣ Checking Claude Code environment configuration..."
echo ""

# Check environment variables in current shell
if [ -z "$CLAUDE_CODE_USE_BEDROCK" ]; then
    echo "⚠️  CLAUDE_CODE_USE_BEDROCK not set in current shell"
    echo "   Add to your shell profile: export CLAUDE_CODE_USE_BEDROCK=1"
else
    echo "✅ CLAUDE_CODE_USE_BEDROCK: $CLAUDE_CODE_USE_BEDROCK"
fi

if [ -z "$ANTHROPIC_MODEL" ]; then
    echo "⚠️  ANTHROPIC_MODEL not set in current shell"
    echo "   Add to your shell profile: export ANTHROPIC_MODEL=$APP_ARN"
elif [ "$ANTHROPIC_MODEL" != "$APP_ARN" ]; then
    echo "⚠️  ANTHROPIC_MODEL points to different ARN"
    echo "   Current: $ANTHROPIC_MODEL"
    echo "   Expected: $APP_ARN"
else
    echo "✅ ANTHROPIC_MODEL: $ANTHROPIC_MODEL"
fi

if [ -z "$AWS_REGION" ]; then
    echo "⚠️  AWS_REGION not set in current shell"
    echo "   Add to your shell profile: export AWS_REGION=$REGION"
else
    echo "✅ AWS_REGION: $AWS_REGION"
fi

if [ -z "$AWS_PROFILE" ]; then
    echo "⚠️  AWS_PROFILE not set in current shell (using default)"
else
    echo "✅ AWS_PROFILE: $AWS_PROFILE"
fi

echo ""
echo "4️⃣ Testing API access..."
echo ""

# Create test payload
TEST_PAYLOAD=$(cat <<EOF
{
  "anthropic_version": "bedrock-2023-05-31",
  "max_tokens": 10,
  "messages": [{"role":"user","content":[{"type":"text","text":"Hi"}]}]
}
EOF
)

# Test API call
echo "$TEST_PAYLOAD" > /tmp/test_payload.json
if aws bedrock-runtime invoke-model \
    --region $REGION $PROFILE_FLAG \
    --model-id $APP_ARN \
    --body fileb:///tmp/test_payload.json \
    /tmp/test_output.json >/dev/null 2>&1; then
    
    RESPONSE=$(cat /tmp/test_output.json | jq -r '.content[0].text' 2>/dev/null || echo "Could not parse response")
    INPUT_TOKENS=$(cat /tmp/test_output.json | jq -r '.usage.input_tokens' 2>/dev/null || echo "N/A")
    OUTPUT_TOKENS=$(cat /tmp/test_output.json | jq -r '.usage.output_tokens' 2>/dev/null || echo "N/A")
    
    echo "✅ API test successful!"
    echo "   Response: $RESPONSE"
    echo "   Tokens: ${INPUT_TOKENS} input, ${OUTPUT_TOKENS} output"
    
    rm -f /tmp/test_payload.json /tmp/test_output.json
else
    echo "❌ API test failed - check permissions and configuration"
    rm -f /tmp/test_payload.json /tmp/test_output.json
    exit 1
fi

echo ""
echo "🎉 Cost monitoring is properly configured!"
echo ""
echo "📊 How to monitor costs:"
echo "   1. Go to AWS Cost Explorer in the AWS Console"
echo "   2. Filter by tags:"
echo "      - Owner: $OWNER_TAG (for user-specific costs)"
echo "      - App: $APP_TAG (for application costs)"
echo "   3. Group by 'Tag' to see cost breakdown"
echo ""
echo "💡 Recommended next steps:"
echo "   1. Set up cost budgets and alerts"
echo "   2. Create monthly cost reports"
echo "   3. Monitor usage patterns in CloudWatch"

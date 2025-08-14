#!/bin/bash

# Deploy Claude Code Cost Monitoring for a specific user
# Usage: ./scripts/deploy-for-user.sh <username> [aws-profile] [region]

set -e

if [ -z "$1" ]; then
    echo "Usage: $0 <username> [aws-profile] [region]"
    echo "Example: $0 alice my-aws-profile us-west-2"
    exit 1
fi

USERNAME=$1
AWS_PROFILE=${2:-""}
REGION=${3:-"us-west-2"}

echo "🚀 Deploying Claude Code cost monitoring for user: $USERNAME"
echo "📍 Region: $REGION"
echo "👤 AWS Profile: ${AWS_PROFILE:-"default"}"
echo ""

# Set profile flag
PROFILE_FLAG=""
if [ ! -z "$AWS_PROFILE" ]; then
    PROFILE_FLAG="--profile $AWS_PROFILE"
fi

# Build the project
echo "📦 Building CDK project..."
npm run build

# Deploy with parameters
echo "🏗️  Deploying CDK stack..."
npx cdk deploy $PROFILE_FLAG \
    --parameters UserName=$USERNAME \
    --require-approval never \
    --outputs-file ./outputs-${USERNAME}.json

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Deployment successful!"
    echo ""
    echo "📋 Next steps for user $USERNAME:"
    echo "1. Add these environment variables to your shell profile (~/.zshrc, ~/.bashrc, etc.):"
    echo ""
    
    # Extract ARN from outputs
    if [ -f "./outputs-${USERNAME}.json" ]; then
        # Try to resolve ARN after deploy by listing profiles
        PROFILE_NAME=$(jq -r '.ClaudeCodeCostMonitoringCdkStack.InferenceProfileName0' "./outputs-${USERNAME}.json" 2>/dev/null || echo "")
        if [ -z "$PROFILE_NAME" ] || [ "$PROFILE_NAME" = "null" ]; then
            PROFILE_NAME="claude-sonnet4-${USERNAME}"
        fi
        ARN=$(aws bedrock list-inference-profiles \
            --region $REGION $PROFILE_FLAG \
            --type-equals APPLICATION \
            --query "inferenceProfileSummaries[?inferenceProfileName=='${PROFILE_NAME}'].inferenceProfileArn | [0]" \
            --output text 2>/dev/null || echo "")
        if [ ! -z "$ARN" ] && [ "$ARN" != "null" ]; then
            echo "   export CLAUDE_CODE_USE_BEDROCK=1"
            echo "   export ANTHROPIC_MODEL=$ARN"
            echo "   export AWS_REGION=$REGION"
            [ ! -z "$AWS_PROFILE" ] && echo "   export AWS_PROFILE=$AWS_PROFILE"
            echo ""
            echo "2. Restart your terminal or run: source ~/.zshrc"
            echo "3. Verify setup: ./scripts/verify-cost-monitoring.sh $USERNAME $AWS_PROFILE $REGION"
        else
            echo "   Could not extract ARN from outputs. Check the stack outputs manually."
        fi
    else
        echo "   Could not find outputs file. Check the stack outputs manually."
    fi
    echo ""
    echo "📊 Cost monitoring will now track usage for:"
    echo "   - Owner: $USERNAME"
    echo "   - App: ClaudeCode"
    echo "   - Environment: production"
else
    echo "❌ Deployment failed!"
    exit 1
fi


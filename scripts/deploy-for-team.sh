#!/bin/bash

# Deploy Claude Code Cost Monitoring for multiple users
# Usage: ./scripts/deploy-for-team.sh "user1,user2,user3" [aws-profile] [region]

set -e

if [ -z "$1" ]; then
    echo "Usage: $0 \"user1,user2,user3\" [aws-profile] [region]"
    echo "Example: $0 \"alice,bob,charlie\" my-aws-profile us-west-2"
    exit 1
fi

USER_LIST=$1
AWS_PROFILE=${2:-""}
REGION=${3:-"us-west-2"}

echo "🚀 Deploying Claude Code cost monitoring for team"
echo "👥 Users: $USER_LIST"
echo "📍 Region: $REGION"
echo "👤 AWS Profile: ${AWS_PROFILE:-"default"}"
echo ""

# Set profile flag
PROFILE_FLAG=""
if [ ! -z "$AWS_PROFILE" ]; then
    PROFILE_FLAG="--profile $AWS_PROFILE"
fi

# Convert comma-separated list to JSON array
USER_ARRAY=$(echo "$USER_LIST" | jq -R 'split(",")')

# Update context file
echo "📝 Updating CDK context..."
cat > cdk.context.json << EOF
{
  "userList": $USER_ARRAY,
  "appName": "ClaudeCode",
  "environment": "production",
  "sourceModelId": "us.anthropic.claude-sonnet-4-20250514-v1:0"
}
EOF

# Build the project
echo "📦 Building CDK project..."
npm run build

# Deploy
echo "🏗️  Deploying CDK stack..."
npx cdk deploy $PROFILE_FLAG \
    --require-approval never \
    --outputs-file ./outputs-team.json

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Deployment successful!"
    echo ""
    echo "📋 Next steps for each user:"
    echo ""
    
    # Parse user list and generate instructions
    IFS=',' read -ra USERS <<< "$USER_LIST"
    for i in "${!USERS[@]}"; do
        USER="${USERS[$i]}"
        echo "👤 User: $USER"
        
        # Extract ARN from outputs
        if [ -f "./outputs-team.json" ]; then
            # Resolve by name
            PROFILE_NAME=$(jq -r ".ClaudeCodeCostMonitoringCdkStack.InferenceProfileName$i" "./outputs-team.json" 2>/dev/null || echo "")
            if [ -z "$PROFILE_NAME" ] || [ "$PROFILE_NAME" = "null" ]; then
                PROFILE_NAME="claude-sonnet4-${USER}"
            fi
            ARN=$(aws bedrock list-inference-profiles \
                --region $REGION $PROFILE_FLAG \
                --type-equals APPLICATION \
                --query "inferenceProfileSummaries[?inferenceProfileName=='${PROFILE_NAME}'].inferenceProfileArn | [0]" \
                --output text 2>/dev/null || echo "")
            if [ ! -z "$ARN" ] && [ "$ARN" != "null" ]; then
                echo "   Add to shell profile (~/.zshrc, ~/.bashrc):"
                echo "   export CLAUDE_CODE_USE_BEDROCK=1"
                echo "   export ANTHROPIC_MODEL=$ARN"
                echo "   export AWS_REGION=$REGION"
                [ ! -z "$AWS_PROFILE" ] && echo "   export AWS_PROFILE=$AWS_PROFILE"
                echo ""
                echo "   Verify: ./scripts/verify-cost-monitoring.sh $USER $AWS_PROFILE $REGION"
            else
                echo "   Could not extract ARN for $USER. Check stack outputs manually."
            fi
        else
            echo "   Could not find outputs file. Check stack outputs manually."
        fi
        echo ""
    done
    
    echo "📊 Cost monitoring tracks usage by:"
    echo "   - Individual users (Owner tag)"
    echo "   - Application (App: ClaudeCode)"
    echo "   - Environment (Environment: production)"
    echo ""
    echo "💡 Use AWS Cost Explorer to view costs grouped by these tags"
else
    echo "❌ Deployment failed!"
    exit 1
fi


#!/bin/bash

# Claude Code Cost Checker
# Usage: ./scripts/check-costs.sh [days-back]

DAYS_BACK=${1:-7}
START_DATE=$(date -v -${DAYS_BACK}d +%Y-%m-%d)
END_DATE=$(date +%Y-%m-%d)

echo "📊 Claude Code コスト監視レポート"
echo "期間: ${START_DATE} から ${END_DATE}"
echo ""

echo "1️⃣ 全体のBedrockコスト:"
aws ce get-cost-and-usage \
  --time-period Start=${START_DATE},End=${END_DATE} \
  --granularity DAILY \
  --metrics BlendedCost \
  --filter '{
    "Dimensions": {
      "Key": "SERVICE", 
      "Values": ["Amazon Bedrock"]
    }
  }' \
  --profile claude-cost-monitor \
  --query 'ResultsByTime[].Total.BlendedCost.Amount' \
  --output table

echo ""
echo "2️⃣ ユーザー別コスト:"
aws ce get-cost-and-usage \
  --time-period Start=${START_DATE},End=${END_DATE} \
  --granularity MONTHLY \
  --metrics BlendedCost \
  --group-by Type=TAG,Key=Owner \
  --filter '{
    "Dimensions": {
      "Key": "SERVICE",
      "Values": ["Amazon Bedrock"]
    }
  }' \
  --profile claude-cost-monitor \
  --query 'ResultsByTime[].Groups[].[Keys[0], Metrics.BlendedCost.Amount]' \
  --output table

echo ""
echo "3️⃣ アプリケーション別コスト:"
aws ce get-cost-and-usage \
  --time-period Start=${START_DATE},End=${END_DATE} \
  --granularity MONTHLY \
  --metrics BlendedCost \
  --group-by Type=TAG,Key=App \
  --filter '{
    "Dimensions": {
      "Key": "SERVICE",
      "Values": ["Amazon Bedrock"]
    }
  }' \
  --profile claude-cost-monitor \
  --query 'ResultsByTime[].Groups[].[Keys[0], Metrics.BlendedCost.Amount]' \
  --output table

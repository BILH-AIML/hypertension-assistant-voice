#!/bin/bash
# Setup CloudFront distribution for HTTPS access to ALB
# This provides valid HTTPS without needing a custom domain

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN}  CloudFront Setup for HTTPS Access     ${NC}"
echo -e "${GREEN}=========================================${NC}"

AWS_REGION="us-east-1"
ALB_DNS="hypertension-assistant-alb-1388113123.us-east-1.elb.amazonaws.com"
DISTRIBUTION_NAME="hypertension-assistant-cf"

echo -e "${GREEN}Step 1: Creating CloudFront distribution...${NC}"
echo -e "${YELLOW}This may take 5-15 minutes to deploy globally${NC}"

# Create distribution config
cat > cloudfront-config.json << EOF
{
  "CallerReference": "hypertension-assistant-$(date +%s)",
  "Comment": "HTTPS distribution for Hypertension Assistant",
  "Enabled": true,
  "Origins": {
    "Quantity": 1,
    "Items": [
      {
        "Id": "ALB-Origin",
        "DomainName": "${ALB_DNS}",
        "CustomOriginConfig": {
          "HTTPPort": 80,
          "HTTPSPort": 443,
          "OriginProtocolPolicy": "http-only",
          "OriginSslProtocols": {
            "Quantity": 1,
            "Items": ["TLSv1.2"]
          },
          "OriginReadTimeout": 60,
          "OriginKeepaliveTimeout": 5
        },
        "ConnectionAttempts": 3,
        "ConnectionTimeout": 10
      }
    ]
  },
  "DefaultCacheBehavior": {
    "TargetOriginId": "ALB-Origin",
    "ViewerProtocolPolicy": "redirect-to-https",
    "AllowedMethods": {
      "Quantity": 7,
      "Items": ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"],
      "CachedMethods": {
        "Quantity": 2,
        "Items": ["GET", "HEAD"]
      }
    },
    "Compress": true,
    "ForwardedValues": {
      "QueryString": true,
      "Cookies": {
        "Forward": "all"
      },
      "Headers": {
        "Quantity": 10,
        "Items": [
          "Host",
          "Origin",
          "Access-Control-Request-Headers",
          "Access-Control-Request-Method",
          "Upgrade",
          "Connection",
          "Sec-WebSocket-Key",
          "Sec-WebSocket-Version",
          "Sec-WebSocket-Protocol",
          "Sec-WebSocket-Extensions"
        ]
      }
    },
    "MinTTL": 0,
    "DefaultTTL": 0,
    "MaxTTL": 0,
    "SmoothStreaming": false
  },
  "CacheBehaviors": {
    "Quantity": 1,
    "Items": [
      {
        "PathPattern": "/ws*",
        "TargetOriginId": "ALB-Origin",
        "ViewerProtocolPolicy": "https-only",
        "AllowedMethods": {
          "Quantity": 7,
          "Items": ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"],
          "CachedMethods": {
            "Quantity": 2,
            "Items": ["GET", "HEAD"]
          }
        },
        "Compress": false,
        "ForwardedValues": {
          "QueryString": true,
          "Cookies": {
            "Forward": "all"
          },
          "Headers": {
            "Quantity": 10,
            "Items": [
              "Host",
              "Origin",
              "Access-Control-Request-Headers",
              "Access-Control-Request-Method",
              "Upgrade",
              "Connection",
              "Sec-WebSocket-Key",
              "Sec-WebSocket-Version",
              "Sec-WebSocket-Protocol",
              "Sec-WebSocket-Extensions"
            ]
          }
        },
        "MinTTL": 0,
        "DefaultTTL": 0,
        "MaxTTL": 0,
        "SmoothStreaming": false
      }
    ]
  },
  "ViewerCertificate": {
    "CloudFrontDefaultCertificate": true,
    "MinimumProtocolVersion": "TLSv1.2_2021"
  },
  "PriceClass": "PriceClass_100"
}
EOF

echo -e "${GREEN}Creating CloudFront distribution...${NC}"
DISTRIBUTION_OUTPUT=$(aws cloudfront create-distribution \
  --distribution-config file://cloudfront-config.json \
  --region us-east-1 2>&1)

if [ $? -eq 0 ]; then
    DISTRIBUTION_ID=$(echo "$DISTRIBUTION_OUTPUT" | grep -o '"Id": "[^"]*"' | head -1 | cut -d'"' -f4)
    CLOUDFRONT_DOMAIN=$(echo "$DISTRIBUTION_OUTPUT" | grep -o '"DomainName": "[^"]*"' | head -1 | cut -d'"' -f4)
    
    echo -e "${GREEN}✓ Distribution created!${NC}"
    echo -e "${GREEN}Distribution ID: $DISTRIBUTION_ID${NC}"
    echo -e "${GREEN}CloudFront Domain: $CLOUDFRONT_DOMAIN${NC}"
    
    echo
    echo -e "${YELLOW}=========================================${NC}"
    echo -e "${YELLOW}  Deployment in Progress...             ${NC}"
    echo -e "${YELLOW}=========================================${NC}"
    echo
    echo -e "${YELLOW}CloudFront is deploying to edge locations worldwide.${NC}"
    echo -e "${YELLOW}This typically takes 5-15 minutes.${NC}"
    echo
    echo -e "${GREEN}Your HTTPS URL (once deployed):${NC}"
    echo -e "  https://${CLOUDFRONT_DOMAIN}"
    echo
    echo -e "${YELLOW}To check deployment status:${NC}"
    echo -e "aws cloudfront get-distribution --id $DISTRIBUTION_ID --query 'Distribution.Status' --output text"
    echo
    echo -e "${YELLOW}Status will change from 'InProgress' to 'Deployed' when ready.${NC}"
    echo
    
    # Save distribution info
    cat > cloudfront-info.txt << INFO
CloudFront Distribution Information
===================================
Distribution ID: $DISTRIBUTION_ID
CloudFront Domain: $CLOUDFRONT_DOMAIN
Status: Deploying (5-15 minutes)

HTTPS URL:
- Chainlit Application: https://${CLOUDFRONT_DOMAIN}

Check Status:
aws cloudfront get-distribution --id $DISTRIBUTION_ID --query 'Distribution.Status' --output text

Wait for Deployment:
aws cloudfront wait distribution-deployed --id $DISTRIBUTION_ID
INFO
    
    echo -e "${GREEN}Distribution info saved to: cloudfront-info.txt${NC}"
    echo
    echo -e "${GREEN}Waiting for deployment to complete...${NC}"
    echo -e "${YELLOW}(This is optional - you can press Ctrl+C to cancel wait)${NC}"
    
    # Optional: Wait for deployment
    aws cloudfront wait distribution-deployed --id $DISTRIBUTION_ID 2>/dev/null && {
        echo
        echo -e "${GREEN}=========================================${NC}"
        echo -e "${GREEN}  Deployment Complete!                   ${NC}"
        echo -e "${GREEN}=========================================${NC}"
        echo
        echo -e "${GREEN}Your application is now accessible via HTTPS:${NC}"
        echo -e "  ${GREEN}https://${CLOUDFRONT_DOMAIN}${NC}"
        echo
        echo -e "${GREEN}The voice microphone should now work!${NC}"
        echo
        echo -e "${GREEN}Test it:${NC}"
        echo -e "  curl -I https://${CLOUDFRONT_DOMAIN}"
        echo
    } || {
        echo
        echo -e "${YELLOW}Still deploying... Check status with:${NC}"
        echo -e "aws cloudfront get-distribution --id $DISTRIBUTION_ID --query 'Distribution.Status'"
    }
    
else
    echo -e "${RED}Error creating distribution:${NC}"
    echo "$DISTRIBUTION_OUTPUT"
    exit 1
fi

# Cleanup
rm -f cloudfront-config.json

echo
echo -e "${GREEN}Setup complete!${NC}"

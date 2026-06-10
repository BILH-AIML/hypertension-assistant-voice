#!/bin/bash
# Setup Application Load Balancer with HTTPS for ECS
# This provides a stable endpoint with SSL/TLS support

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN}  ALB Setup with HTTPS for ECS          ${NC}"
echo -e "${GREEN}=========================================${NC}"

AWS_REGION="us-east-1"
CLUSTER_NAME="DevCluster"
SERVICE_NAME="hypertension-assistant-service"
ALB_NAME="hypertension-assistant-alb"
TG_NAME="hypertension-assistant-tg"
ALB_SG_NAME="hypertension-assistant-alb-sg"

# Step 1: Get VPC and Subnets from ECS
echo -e "${GREEN}Step 1: Getting ECS task network configuration...${NC}"
TASK_ARN=$(aws ecs list-tasks --cluster $CLUSTER_NAME --service-name $SERVICE_NAME --region $AWS_REGION --desired-status RUNNING --query 'taskArns[0]' --output text)

if [ -z "$TASK_ARN" ] || [ "$TASK_ARN" == "None" ]; then
    echo -e "${RED}Error: No running ECS tasks found${NC}"
    exit 1
fi

SUBNET_ID=$(aws ecs describe-tasks --cluster $CLUSTER_NAME --tasks $TASK_ARN --region $AWS_REGION --query 'tasks[0].attachments[0].details[?name==`subnetId`].value' --output text)
VPC_ID=$(aws ec2 describe-subnets --subnet-ids $SUBNET_ID --region $AWS_REGION --query 'Subnets[0].VpcId' --output text)

echo -e "${GREEN}✓ VPC ID: $VPC_ID${NC}"

# Get all public subnets in VPC (ALB needs at least 2 AZs)
echo -e "${GREEN}Step 2: Finding public subnets...${NC}"
SUBNET_IDS=$(aws ec2 describe-subnets \
    --filters "Name=vpc-id,Values=$VPC_ID" \
    --region $AWS_REGION \
    --query 'Subnets[?MapPublicIpOnLaunch==`true`].SubnetId' \
    --output text)

if [ -z "$SUBNET_IDS" ]; then
    echo -e "${YELLOW}No public subnets found, using all subnets...${NC}"
    SUBNET_IDS=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" --region $AWS_REGION --query 'Subnets[*].SubnetId' --output text)
fi

SUBNET_COUNT=$(echo $SUBNET_IDS | wc -w)
if [ $SUBNET_COUNT -lt 2 ]; then
    echo -e "${RED}Error: ALB requires subnets in at least 2 availability zones. Found: $SUBNET_COUNT${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Found $SUBNET_COUNT subnets in different AZs${NC}"

# Step 3: Create Security Group for ALB
echo -e "${GREEN}Step 3: Creating security group for ALB...${NC}"
ALB_SG_ID=$(aws ec2 create-security-group \
    --group-name $ALB_SG_NAME \
    --description "Security group for Hypertension Assistant ALB" \
    --vpc-id $VPC_ID \
    --region $AWS_REGION \
    --query 'GroupId' \
    --output text 2>&1)

if [[ $ALB_SG_ID == *"InvalidGroup.Duplicate"* ]]; then
    echo -e "${YELLOW}Security group already exists, retrieving ID...${NC}"
    ALB_SG_ID=$(aws ec2 describe-security-groups \
        --filters "Name=group-name,Values=$ALB_SG_NAME" "Name=vpc-id,Values=$VPC_ID" \
        --region $AWS_REGION \
        --query 'SecurityGroups[0].GroupId' \
        --output text)
fi

echo -e "${GREEN}✓ ALB Security Group: $ALB_SG_ID${NC}"

# Add ingress rules
echo -e "${GREEN}Step 4: Configuring security group rules...${NC}"
aws ec2 authorize-security-group-ingress --group-id $ALB_SG_ID --protocol tcp --port 80 --cidr 0.0.0.0/0 --region $AWS_REGION 2>/dev/null
aws ec2 authorize-security-group-ingress --group-id $ALB_SG_ID --protocol tcp --port 443 --cidr 0.0.0.0/0 --region $AWS_REGION 2>/dev/null
echo -e "${GREEN}✓ Ingress rules configured (HTTP:80, HTTPS:443)${NC}"

# Step 5: Create ALB
echo -e "${GREEN}Step 5: Creating Application Load Balancer...${NC}"
ALB_ARN=$(aws elbv2 create-load-balancer \
    --name $ALB_NAME \
    --subnets $SUBNET_IDS \
    --security-groups $ALB_SG_ID \
    --scheme internet-facing \
    --type application \
    --ip-address-type ipv4 \
    --region $AWS_REGION \
    --query 'LoadBalancers[0].LoadBalancerArn' \
    --output text 2>&1)

if [[ $ALB_ARN == *"DuplicateLoadBalancerName"* ]]; then
    echo -e "${YELLOW}ALB already exists, retrieving ARN...${NC}"
    ALB_ARN=$(aws elbv2 describe-load-balancers \
        --names $ALB_NAME \
        --region $AWS_REGION \
        --query 'LoadBalancers[0].LoadBalancerArn' \
        --output text)
fi

echo -e "${GREEN}✓ ALB Created${NC}"

# Get ALB DNS name
ALB_DNS=$(aws elbv2 describe-load-balancers \
    --load-balancer-arns $ALB_ARN \
    --region $AWS_REGION \
    --query 'LoadBalancers[0].DNSName' \
    --output text)
echo -e "${GREEN}✓ ALB DNS: $ALB_DNS${NC}"

# Step 6: Create Target Group
echo -e "${GREEN}Step 6: Creating target group...${NC}"
TG_ARN=$(aws elbv2 create-target-group \
    --name $TG_NAME \
    --protocol HTTP \
    --port 8100 \
    --vpc-id $VPC_ID \
    --target-type ip \
    --health-check-path / \
    --health-check-interval-seconds 30 \
    --health-check-timeout-seconds 5 \
    --healthy-threshold-count 2 \
    --unhealthy-threshold-count 3 \
    --matcher HttpCode=200,301,302 \
    --region $AWS_REGION \
    --query 'TargetGroups[0].TargetGroupArn' \
    --output text 2>&1)

if [[ $TG_ARN == *"DuplicateTargetGroupName"* ]]; then
    echo -e "${YELLOW}Target group already exists, retrieving ARN...${NC}"
    TG_ARN=$(aws elbv2 describe-target-groups \
        --names $TG_NAME \
        --region $AWS_REGION \
        --query 'TargetGroups[0].TargetGroupArn' \
        --output text)
fi

echo -e "${GREEN}✓ Target Group Created${NC}"

# Step 7: Register ECS task as target
echo -e "${GREEN}Step 7: Registering ECS task with target group...${NC}"
ENI_ID=$(aws ecs describe-tasks --cluster $CLUSTER_NAME --tasks $TASK_ARN --region $AWS_REGION --query 'tasks[0].attachments[0].details[?name==`networkInterfaceId`].value' --output text)
TASK_IP=$(aws ec2 describe-network-interfaces --network-interface-ids $ENI_ID --region $AWS_REGION --query 'NetworkInterfaces[0].PrivateIpAddress' --output text)

aws elbv2 register-targets \
    --target-group-arn $TG_ARN \
    --targets Id=$TASK_IP,Port=8100 \
    --region $AWS_REGION

echo -e "${GREEN}✓ ECS task registered: $TASK_IP:8100${NC}"

# Step 8: Update ECS task security group to allow ALB traffic
echo -e "${GREEN}Step 8: Updating ECS task security group...${NC}"
TASK_SG_ID=$(aws ec2 describe-network-interfaces --network-interface-ids $ENI_ID --region $AWS_REGION --query 'NetworkInterfaces[0].Groups[0].GroupId' --output text)

# Allow traffic from ALB security group to port 8100
aws ec2 authorize-security-group-ingress \
    --group-id $TASK_SG_ID \
    --protocol tcp \
    --port 8100 \
    --source-group $ALB_SG_ID \
    --region $AWS_REGION 2>/dev/null

echo -e "${GREEN}✓ Security group updated to allow ALB traffic${NC}"

# Step 9: Create HTTP Listener (will redirect to HTTPS later)
echo -e "${GREEN}Step 9: Creating HTTP listener...${NC}"
HTTP_LISTENER=$(aws elbv2 create-listener \
    --load-balancer-arn $ALB_ARN \
    --protocol HTTP \
    --port 80 \
    --default-actions Type=forward,TargetGroupArn=$TG_ARN \
    --region $AWS_REGION \
    --query 'Listeners[0].ListenerArn' \
    --output text 2>&1)

if [[ $HTTP_LISTENER == *"DuplicateListener"* ]]; then
    echo -e "${YELLOW}HTTP listener already exists${NC}"
    HTTP_LISTENER=$(aws elbv2 describe-listeners \
        --load-balancer-arn $ALB_ARN \
        --region $AWS_REGION \
        --query 'Listeners[?Port==`80`].ListenerArn' \
        --output text)
else
    echo -e "${GREEN}✓ HTTP listener created${NC}"
fi

echo
echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN}  ALB Setup Complete!                    ${NC}"
echo -e "${GREEN}=========================================${NC}"
echo
echo -e "${YELLOW}ALB DNS Name:${NC}"
echo -e "${GREEN}http://$ALB_DNS${NC}"
echo
echo -e "${YELLOW}Your application is accessible at:${NC}"
echo -e "  http://$ALB_DNS"
echo
echo -e "${YELLOW}This solves your VPN port 8100 restriction!${NC}"
echo -e "  - ALB listens on port 80 (and 443 for HTTPS)"
echo -e "  - ALB forwards internally to port 8100 on ECS tasks"
echo -e "  - You access via standard HTTP/HTTPS ports"
echo
echo -e "${GREEN}Next Steps for HTTPS:${NC}"
echo -e "${YELLOW}1. Get a domain name (if you don't have one)${NC}"
echo -e "${YELLOW}2. Create SSL certificate in AWS Certificate Manager (ACM):${NC}"
echo -e "   - Go to ACM console: https://console.aws.amazon.com/acm"
echo -e "   - Request a public certificate for your domain"
echo -e "   - Validate domain ownership (DNS or email)"
echo
echo -e "${YELLOW}3. Add HTTPS listener with certificate:${NC}"
echo -e "   aws elbv2 create-listener \\"
echo -e "     --load-balancer-arn $ALB_ARN \\"
echo -e "     --protocol HTTPS --port 443 \\"
echo -e "     --certificates CertificateArn=YOUR_CERT_ARN \\"
echo -e "     --default-actions Type=forward,TargetGroupArn=$TG_ARN \\"
echo -e "     --region $AWS_REGION"
echo
echo -e "${YELLOW}4. Update Route 53 or your DNS to point to ALB:${NC}"
echo -e "   Create CNAME: yourdomain.com -> $ALB_DNS"
echo
echo -e "${YELLOW}5. (Optional) Redirect HTTP to HTTPS:${NC}"
echo -e "   aws elbv2 modify-listener \\"
echo -e "     --listener-arn $HTTP_LISTENER \\"
echo -e "     --default-actions Type=redirect,RedirectConfig='{Protocol=HTTPS,Port=443,StatusCode=HTTP_301}' \\"
echo -e "     --region $AWS_REGION"
echo
echo -e "${YELLOW}Testing your deployment:${NC}"
echo -e "  curl http://$ALB_DNS"
echo

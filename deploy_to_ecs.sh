#!/bin/bash
# Hypertension Assistant - AWS ECS Deployment Script
# This script automates the deployment using your existing .env file

# Set up colors for better readability
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Print header
echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN}  Hypertension Assistant - ECS Deploy   ${NC}"
echo -e "${GREEN}  (Using .env file for configuration)   ${NC}"
echo -e "${GREEN}=========================================${NC}"

# Load environment variables from .env file
ENV_FILE=".env"

if [ ! -f "$ENV_FILE" ]; then
    echo -e "${RED}Error: .env file not found at $ENV_FILE${NC}"
    echo -e "${YELLOW}Please ensure your .env file exists with Azure credentials${NC}"
    exit 1
fi

echo -e "${GREEN}Loading configuration from $ENV_FILE...${NC}"
set -a  # automatically export all variables
source "$ENV_FILE"
set +a

# Verify required variables are set
REQUIRED_VARS=(
    "AZURE_OPENAI_ENDPOINT"
    "AZURE_OPENAI_DEPLOYMENT"
    "AZURE_OPENAI_API_KEY"
    "AZURE_SEARCH_ENDPOINT"
    "AZURE_SEARCH_INDEX"
    "AZURE_SEARCH_API_KEY"
)

MISSING_VARS=()
for var in "${REQUIRED_VARS[@]}"; do
    if [ -z "${!var}" ]; then
        MISSING_VARS+=("$var")
    fi
done

if [ ${#MISSING_VARS[@]} -gt 0 ]; then
    echo -e "${RED}Error: Missing required environment variables in .env file:${NC}"
    for var in "${MISSING_VARS[@]}"; do
        echo -e "${RED}  - $var${NC}"
    done
    exit 1
fi

echo -e "${GREEN}✓ All required Azure credentials loaded${NC}"
echo

# Configuration - update these values as needed
AWS_REGION="us-east-1"  # The AWS region to deploy to
ECR_REPOSITORY_NAME="hypertension-assistant"  # ECR repository name
ECS_CLUSTER_NAME="DevCluster"  # ECS cluster name
ECS_SERVICE_NAME="hypertension-assistant-service"  # ECS service name
APP_NAME="hypertension-assistant"  # Application name used for task definition
LOG_GROUP_NAME="/ecs/$APP_NAME"  # CloudWatch log group name
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query "Account" --output text)

if [ -z "$AWS_ACCOUNT_ID" ]; then
    echo -e "${RED}Error: Failed to get AWS account ID. Make sure you're logged in with the AWS CLI.${NC}"
    exit 1
fi

echo -e "${YELLOW}Using AWS Account ID: $AWS_ACCOUNT_ID${NC}"
echo -e "${YELLOW}Using AWS Region: $AWS_REGION${NC}"
echo

# Step 1: Create ECR Repository (if it doesn't exist)
echo -e "${GREEN}Step 1: Creating ECR Repository...${NC}"
aws ecr describe-repositories --repository-names $ECR_REPOSITORY_NAME --region $AWS_REGION > /dev/null 2>&1
if [ $? -ne 0 ]; then
    aws ecr create-repository --repository-name $ECR_REPOSITORY_NAME --region $AWS_REGION
    echo -e "${GREEN}✓ ECR repository created successfully${NC}"
else
    echo -e "${GREEN}✓ ECR repository already exists${NC}"
fi

# Step 2: Create CloudWatch Log Group (if it doesn't exist)
echo -e "${GREEN}Step 2: Creating CloudWatch Log Group...${NC}"
aws logs describe-log-groups --log-group-name-prefix "$LOG_GROUP_NAME" --region $AWS_REGION | grep "$LOG_GROUP_NAME" > /dev/null 2>&1
if [ $? -ne 0 ]; then
    aws logs create-log-group --log-group-name "$LOG_GROUP_NAME" --region $AWS_REGION
    aws logs put-retention-policy --log-group-name "$LOG_GROUP_NAME" --retention-in-days 14 --region $AWS_REGION
    echo -e "${GREEN}✓ CloudWatch Log Group created successfully${NC}"
else
    echo -e "${GREEN}✓ CloudWatch Log Group already exists${NC}"
fi

# Step 3: Authenticate Docker to ECR
echo -e "${GREEN}Step 3: Authenticating Docker to ECR...${NC}"
aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com
if [ $? -ne 0 ]; then
    echo -e "${RED}Error: Failed to authenticate Docker to ECR${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Docker authenticated to ECR successfully${NC}"

# Step 4: Build and tag Docker image
echo -e "${GREEN}Step 4: Building and tagging Docker image...${NC}"
docker build --platform=linux/amd64 -t $ECR_REPOSITORY_NAME .
if [ $? -ne 0 ]; then
    echo -e "${RED}Error: Failed to build Docker image${NC}"
    exit 1
fi

docker tag $ECR_REPOSITORY_NAME:latest $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPOSITORY_NAME:latest
if [ $? -ne 0 ]; then
    echo -e "${RED}Error: Failed to tag Docker image${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Docker image built and tagged successfully${NC}"

# Step 5: Push Docker image to ECR
echo -e "${GREEN}Step 5: Pushing Docker image to ECR...${NC}"
docker push $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPOSITORY_NAME:latest
if [ $? -ne 0 ]; then
    echo -e "${RED}Error: Failed to push Docker image to ECR${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Docker image pushed to ECR successfully${NC}"

# Step 6: Update task definition with configuration
echo -e "${GREEN}Step 6: Updating task definition...${NC}"
ECR_REPO_URI="$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPOSITORY_NAME"

# Create updated task definition using environment variables
cp ecs-task-definition.json updated-task-definition.json
perl -i -pe "s|YOUR_ACCOUNT_ID|$AWS_ACCOUNT_ID|g" updated-task-definition.json
perl -i -pe "s|YOUR_ECR_REPO_URI|$ECR_REPO_URI|g" updated-task-definition.json
perl -i -pe "s|REGION|$AWS_REGION|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_OPENAI_API_KEY|$AZURE_OPENAI_API_KEY|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_OPENAI_ENDPOINT|$AZURE_OPENAI_ENDPOINT|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_OPENAI_DEPLOYMENT|$AZURE_OPENAI_DEPLOYMENT|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_ENDPOINT|$AZURE_SEARCH_ENDPOINT|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_INDEX|$AZURE_SEARCH_INDEX|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_API_KEY|$AZURE_SEARCH_API_KEY|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_SEMANTIC_CONFIGURATION|$AZURE_SEARCH_SEMANTIC_CONFIGURATION|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_IDENTIFIER_FIELD|$AZURE_SEARCH_IDENTIFIER_FIELD|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_CONTENT_FIELD|$AZURE_SEARCH_CONTENT_FIELD|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_TITLE_FIELD|$AZURE_SEARCH_TITLE_FIELD|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_EMBEDDING_FIELD|$AZURE_SEARCH_EMBEDDING_FIELD|g" updated-task-definition.json
perl -i -pe "s|YOUR_AZURE_SEARCH_USE_VECTOR_QUERY|$AZURE_SEARCH_USE_VECTOR_QUERY|g" updated-task-definition.json

# Verify JSON validity
if ! jq empty updated-task-definition.json 2>/dev/null; then
    echo -e "${RED}Error: Generated task definition is not valid JSON${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Task definition updated successfully${NC}"

# Step 7: Create the ECS Cluster if it doesn't exist
echo -e "${GREEN}Step 7: Creating ECS Cluster (if it doesn't exist)...${NC}"
aws ecs describe-clusters --clusters $ECS_CLUSTER_NAME --region $AWS_REGION | grep "status" | grep "ACTIVE" > /dev/null
if [ $? -ne 0 ]; then
    aws ecs create-cluster --cluster-name $ECS_CLUSTER_NAME --region $AWS_REGION
    echo -e "${GREEN}✓ ECS cluster created successfully${NC}"
else
    echo -e "${GREEN}✓ ECS cluster already exists${NC}"
fi

# Step 8: Register task definition
echo -e "${GREEN}Step 8: Registering task definition...${NC}"
aws ecs register-task-definition --cli-input-json file://updated-task-definition.json --region $AWS_REGION
if [ $? -ne 0 ]; then
    echo -e "${RED}Error: Failed to register task definition${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Task definition registered successfully${NC}"

# Step 9: Setup networking
echo -e "${GREEN}Step 9: Using default networking settings (no VPC constraints)...${NC}"
echo -e "${GREEN}✓ Using AWS ECS default networking${NC}"
echo -e "${YELLOW}   This ensures outbound internet connectivity for Azure services${NC}"

# Step 10: Create or update ECS service
echo -e "${GREEN}Step 10: Creating or updating ECS service...${NC}"

aws ecs describe-services --cluster $ECS_CLUSTER_NAME --services $ECS_SERVICE_NAME --region $AWS_REGION | grep "ACTIVE" > /dev/null
if [ $? -eq 0 ]; then
    echo -e "${YELLOW}Service already exists. Updating...${NC}"
    aws ecs update-service \
      --cluster $ECS_CLUSTER_NAME \
      --service $ECS_SERVICE_NAME \
      --task-definition $APP_NAME \
      --desired-count 1 \
      --region $AWS_REGION
else
    echo -e "${YELLOW}Creating new service...${NC}"
    
    # Try to get default VPC first
    VPC_ID=$(aws ec2 describe-vpcs --filters "Name=isDefault,Values=true" --query "Vpcs[0].VpcId" --output text --region $AWS_REGION)
    
    # If no default VPC, get any VPC
    if [ -z "$VPC_ID" ] || [ "$VPC_ID" == "None" ]; then
        echo -e "${YELLOW}No default VPC found, looking for any available VPC...${NC}"
        VPC_ID=$(aws ec2 describe-vpcs --query "Vpcs[0].VpcId" --output text --region $AWS_REGION)
    fi
    
    if [ -z "$VPC_ID" ] || [ "$VPC_ID" == "None" ]; then
        echo -e "${RED}Error: No VPC found in region $AWS_REGION${NC}"
        echo -e "${YELLOW}Creating a default VPC...${NC}"
        aws ec2 create-default-vpc --region $AWS_REGION
        if [ $? -ne 0 ]; then
            echo -e "${RED}Failed to create default VPC. Please create one manually or use a different region.${NC}"
            exit 1
        fi
        echo -e "${GREEN}✓ Default VPC created${NC}"
        VPC_ID=$(aws ec2 describe-vpcs --filters "Name=isDefault,Values=true" --query "Vpcs[0].VpcId" --output text --region $AWS_REGION)
    fi
    
    # Get all subnets with public access in the VPC
    SUBNETS=$(aws ec2 describe-subnets \
        --filters "Name=vpc-id,Values=$VPC_ID" "Name=map-public-ip-on-launch,Values=true" \
        --query "Subnets[*].SubnetId" \
        --output text \
        --region $AWS_REGION | tr '\t' ',')
    
    # If no public subnets found, get any subnets
    if [ -z "$SUBNETS" ]; then
        echo -e "${YELLOW}No public subnets found, using any available subnets...${NC}"
        SUBNETS=$(aws ec2 describe-subnets \
            --filters "Name=vpc-id,Values=$VPC_ID" \
            --query "Subnets[*].SubnetId" \
            --output text \
            --region $AWS_REGION | tr '\t' ',')
    fi
    
    if [ -z "$SUBNETS" ]; then
        echo -e "${RED}Error: No subnets found in VPC $VPC_ID${NC}"
        exit 1
    fi
    
    echo -e "${YELLOW}Using VPC: $VPC_ID${NC}"
    echo -e "${YELLOW}Using subnets: $SUBNETS${NC}"
    echo -e "${YELLOW}Public IP: ENABLED${NC}"
    
    aws ecs create-service \
      --cluster $ECS_CLUSTER_NAME \
      --service-name $ECS_SERVICE_NAME \
      --task-definition $APP_NAME \
      --desired-count 1 \
      --launch-type FARGATE \
      --network-configuration "awsvpcConfiguration={subnets=[$SUBNETS],assignPublicIp=ENABLED}" \
      --region $AWS_REGION
fi

if [ $? -ne 0 ]; then
    echo -e "${RED}Error: Failed to create/update ECS service${NC}"
    exit 1
fi
echo -e "${GREEN}✓ ECS service created/updated successfully${NC}"

# Step 11: Checking service status
echo -e "${GREEN}Step 11: Checking service status...${NC}"
echo -e "${YELLOW}Waiting for service to initialize (30 seconds)...${NC}"
sleep 30

SERVICE_STATUS=$(aws ecs describe-services --cluster $ECS_CLUSTER_NAME --services $ECS_SERVICE_NAME --region $AWS_REGION --query "services[0].status" --output text)
if [ "$SERVICE_STATUS" != "ACTIVE" ]; then
    echo -e "${RED}Error: Service is not active. Status: $SERVICE_STATUS${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Service is active${NC}"

RUNNING_COUNT=$(aws ecs describe-services --cluster $ECS_CLUSTER_NAME --services $ECS_SERVICE_NAME --region $AWS_REGION --query "services[0].runningCount" --output text)
if [ "$RUNNING_COUNT" -eq 0 ]; then
    echo -e "${RED}Error: No running tasks found for the service${NC}"
    echo -e "${YELLOW}Recent service events:${NC}"
    aws ecs describe-services --cluster $ECS_CLUSTER_NAME --services $ECS_SERVICE_NAME --region $AWS_REGION --query "services[0].events[0:5].[createdAt,message]"
    exit 1
fi

echo -e "${GREEN}✓ Found $RUNNING_COUNT running tasks${NC}"

# Step 12: Get task information
echo -e "${GREEN}Step 12: Getting deployed task information...${NC}"
TASK_ARN=$(aws ecs list-tasks --cluster $ECS_CLUSTER_NAME --service-name $ECS_SERVICE_NAME --region $AWS_REGION --query "taskArns[0]" --output text)
if [ -z "$TASK_ARN" ] || [ "$TASK_ARN" == "None" ]; then
    echo -e "${RED}Error: No tasks found for the service${NC}"
    exit 1
fi

echo -e "${YELLOW}Task ARN: $TASK_ARN${NC}"

ENI_ID=$(aws ecs describe-tasks --cluster $ECS_CLUSTER_NAME --tasks $TASK_ARN --region $AWS_REGION \
  --query "tasks[0].attachments[0].details[?name=='networkInterfaceId'].value" --output text)

if [ -z "$ENI_ID" ] || [ "$ENI_ID" == "None" ]; then
    echo -e "${RED}Error: Could not find network interface for the task${NC}"
    exit 1
fi

PUBLIC_IP=$(aws ec2 describe-network-interfaces --network-interface-ids $ENI_ID --region $AWS_REGION \
  --query "NetworkInterfaces[0].Association.PublicIp" --output text)

if [ -z "$PUBLIC_IP" ] || [ "$PUBLIC_IP" == "None" ]; then
    echo -e "${RED}Error: Could not find public IP for the task${NC}"
    exit 1
fi

# Step 13: Configure security group for port 8100
echo -e "${GREEN}Step 13: Configuring security group for port 8100...${NC}"

SG_ID=$(aws ec2 describe-network-interfaces --network-interface-ids $ENI_ID --region $AWS_REGION \
  --query 'NetworkInterfaces[0].Groups[0].GroupId' --output text)

if [ -n "$SG_ID" ] && [ "$SG_ID" != "None" ]; then
    echo -e "${YELLOW}Security Group: $SG_ID${NC}"
    
    # Check if port 8100 rule already exists
    EXISTING_RULE=$(aws ec2 describe-security-groups --group-ids $SG_ID --region $AWS_REGION \
      --query "SecurityGroups[0].IpPermissions[?FromPort==\`8100\` && ToPort==\`8100\`]" --output text)
    
    if [ -z "$EXISTING_RULE" ]; then
        echo -e "${YELLOW}Adding inbound rule for port 8100...${NC}"
        aws ec2 authorize-security-group-ingress \
          --group-id $SG_ID \
          --protocol tcp \
          --port 8100 \
          --cidr 0.0.0.0/0 \
          --region $AWS_REGION 2>/dev/null
        
        if [ $? -eq 0 ]; then
            echo -e "${GREEN}✓ Port 8100 opened in security group${NC}"
        else
            echo -e "${YELLOW}Warning: Port 8100 rule may already exist or failed to add${NC}"
        fi
    else
        echo -e "${GREEN}✓ Port 8100 already open in security group${NC}"
    fi
fi

# Final output
echo
echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN}  Deployment Completed Successfully!     ${NC}"
echo -e "${GREEN}=========================================${NC}"
echo
echo -e "${YELLOW}Application URL: http://$PUBLIC_IP:8100${NC}"
echo
echo -e "${YELLOW}Next Steps:${NC}"
echo -e "1. Test the application: curl http://$PUBLIC_IP:8100"
echo -e "2. Set up API Gateway for HTTPS if needed"
echo
echo -e "${YELLOW}To check service status:${NC}"
echo -e "aws ecs describe-services --cluster $ECS_CLUSTER_NAME --services $ECS_SERVICE_NAME --region $AWS_REGION"
echo
echo -e "${YELLOW}To view logs:${NC}"
echo -e "aws logs tail $LOG_GROUP_NAME --follow --region $AWS_REGION"
echo
echo -e "${YELLOW}To stop the service:${NC}"
echo -e "aws ecs update-service --cluster $ECS_CLUSTER_NAME --service $ECS_SERVICE_NAME --desired-count 0 --region $AWS_REGION"
echo

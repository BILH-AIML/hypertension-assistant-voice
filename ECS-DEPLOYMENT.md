# AWS ECS Deployment Guide

## Prerequisites
- AWS CLI configured
- Docker installed
- AWS account with ECS permissions
- ECR repository created

## Step 1: Build and Push Image to ECR

```bash
# Login to ECR
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <account-id>.dkr.ecr.us-east-1.amazonaws.com

# Build image
cd 01-getting-started-function-calling
docker build -t hypertension-assistant .

# Tag image
docker tag hypertension-assistant:latest <account-id>.dkr.ecr.us-east-1.amazonaws.com/hypertension-assistant:latest

# Push to ECR
docker push <account-id>.dkr.ecr.us-east-1.amazonaws.com/hypertension-assistant:latest
```

## Step 2: Set Environment Variables in ECS

When creating your ECS Task Definition, add these environment variables:

```json
{
  "environment": [
    {"name": "CHAINLIT_PORT", "value": "8100"},
    {"name": "AZURE_OPENAI_API_KEY", "value": "your-api-key"},
    {"name": "AZURE_OPENAI_ENDPOINT", "value": "your-endpoint"},
    {"name": "AZURE_OPENAI_DEPLOYMENT", "value": "your-deployment"},
    {"name": "AZURE_SEARCH_ENDPOINT", "value": "your-search-endpoint"},
    {"name": "AZURE_SEARCH_INDEX", "value": "your-index"},
    {"name": "AZURE_SEARCH_API_KEY", "value": "your-search-key"},
    {"name": "AZURE_SEARCH_SEMANTIC_CONFIGURATION", "value": "your-config"},
    {"name": "AZURE_SEARCH_IDENTIFIER_FIELD", "value": "content_id"},
    {"name": "AZURE_SEARCH_CONTENT_FIELD", "value": "content_text"},
    {"name": "AZURE_SEARCH_TITLE_FIELD", "value": "document_title"},
    {"name": "AZURE_SEARCH_EMBEDDING_FIELD", "value": "content_embedding"},
    {"name": "AZURE_SEARCH_USE_VECTOR_QUERY", "value": "true"}
  ]
}
```

## Step 3: Create ECS Task Definition

```json
{
  "family": "hypertension-assistant",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "512",
  "memory": "1024",
  "containerDefinitions": [
    {
      "name": "hypertension-assistant",
      "image": "<account-id>.dkr.ecr.us-east-1.amazonaws.com/hypertension-assistant:latest",
      "portMappings": [
        {
          "containerPort": 8100,
          "protocol": "tcp"
        }
      ],
      "environment": [
        // Add environment variables from Step 2
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/hypertension-assistant",
          "awslogs-region": "us-east-1",
          "awslogs-stream-prefix": "ecs"
        }
      }
    }
  ]
}
```

## Step 4: Create ECS Service

```bash
aws ecs create-service \
  --cluster your-cluster \
  --service-name hypertension-assistant \
  --task-definition hypertension-assistant \
  --desired-count 1 \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[subnet-xxx],securityGroups=[sg-xxx],assignPublicIp=ENABLED}"
```

## Step 5: Configure Load Balancer (Optional)

Create an Application Load Balancer:
- Target Group: Port 8100
- Health Check Path: /
- Configure security groups to allow traffic on port 8100

## Security Best Practices

1. **Use AWS Secrets Manager** for sensitive data:
```json
{
  "secrets": [
    {"name": "AZURE_OPENAI_API_KEY", "valueFrom": "arn:aws:secretsmanager:region:account:secret:name"},
    {"name": "AZURE_SEARCH_API_KEY", "valueFrom": "arn:aws:secretsmanager:region:account:secret:name"}
  ]
}
```

2. **Network Security**:
   - Use private subnets with NAT Gateway
   - Restrict security group ingress
   - Enable VPC Flow Logs

3. **Monitoring**:
   - Enable CloudWatch Container Insights
   - Set up alarms for CPU/Memory
   - Monitor application logs

## Testing

Access your service at:
- Direct: `http://<public-ip>:8100`
- ALB: `http://<alb-dns-name>`

## Troubleshooting

Check logs:
```bash
aws logs tail /ecs/hypertension-assistant --follow
```

Check service events:
```bash
aws ecs describe-services --cluster your-cluster --services hypertension-assistant

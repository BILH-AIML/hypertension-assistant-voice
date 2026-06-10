# Use Python 3.11 slim image
FROM python:3.11-slim

# Set working directory
WORKDIR /app

# Install system dependencies including curl for health checks and comprehensive font support
RUN apt-get update && apt-get install -y \
    build-essential \
    curl \
    fonts-liberation \
    fonts-dejavu \
    fonts-dejavu-core \
    fonts-dejavu-extra \
    fonts-noto \
    fonts-noto-cjk \
    fonts-noto-color-emoji \
    fontconfig \
    && fc-cache -f -v \
    && rm -rf /var/lib/apt/lists/*

# Install Python dependencies
RUN pip install --no-cache-dir \
    websockets>=14.1 \
    chainlit>=2.0.3 \
    aiohttp>=3.11.11 \
    aiohttp-cors>=0.7.0 \
    azure-identity>=1.19.0 \
    azure-search-documents>=11.4.0 \
    python-dotenv>=1.0.1 \
    numpy>=2.2.2

# Copy application files
COPY . .

# Ensure public directory and .chainlit config are accessible
# Set proper permissions for static assets
RUN chmod -R 755 /app/public && \
    chmod -R 755 /app/.chainlit

# Expose port 8100
EXPOSE 8100

# Set environment variable for Python to run in unbuffered mode
ENV PYTHONUNBUFFERED=1

# Default port (can be overridden by environment variables)
ENV CHAINLIT_PORT=8100

# Disable Chainlit telemetry and force fresh frontend
ENV CHAINLIT_TELEMETRY=false
ENV CHAINLIT_DEV_MODE=false

# Environment variables will be provided by ECS task definition
# No hardcoded credentials in the image

# Run the application
CMD ["chainlit", "run", "chat.py", "--port", "8100", "--host", "0.0.0.0"]

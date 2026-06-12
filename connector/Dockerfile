FROM python:3.11-slim

# Set environment variables
ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PYTHONPATH=/app

# Install system dependencies
RUN apt-get update && apt-get install -y \
    build-essential \
    curl \
    postgresql-client \
    && rm -rf /var/lib/apt/lists/*

# Set work directory
WORKDIR /app

# Install Python dependencies
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy project
COPY . .

# Generate Prisma client
RUN prisma generate

# Expose port
EXPOSE 8000

# svc-pgvector vendor patch: boot via entrypoint that ensures the pgvector
# extension + Prisma schema before launching uvicorn (see entrypoint.sh).
RUN chmod +x entrypoint.sh
ENTRYPOINT ["./entrypoint.sh"] 
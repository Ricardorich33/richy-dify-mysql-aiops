FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip \
    && pip install --no-cache-dir -r requirements.txt

RUN useradd --system --create-home --uid 10001 richy-mcp
USER richy-mcp

EXPOSE 8081

CMD ["python", "-m", "mysql_mcp_server.server"]

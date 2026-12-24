FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080 \
    BADMINTON_DATA_DIR=/app/data \
    BADMINTON_WEB_DIST=/app/dist/web \
    BADMINTON_RELEASES_DIR=/app/releases

WORKDIR /app

COPY backend/online_server/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY backend/online_server/server.py .
COPY data/game_bootstrap_seed.json ./seed_game_data.json
COPY backend/online_server/static ./static
COPY dist/web /app/dist/web
RUN mkdir -p /app/data /app/releases

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import os, urllib.request; urllib.request.urlopen('http://127.0.0.1:' + os.getenv('PORT', '8080') + '/health', timeout=3)"

CMD ["sh", "-c", "uvicorn server:app --host 0.0.0.0 --port ${PORT:-8080} --ws-ping-interval 20 --ws-ping-timeout 20 --proxy-headers --forwarded-allow-ips='*'"]

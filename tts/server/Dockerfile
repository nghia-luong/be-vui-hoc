FROM python:3.11-slim
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg espeak-ng \
 && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir vieneu==3.8.7
WORKDIR /app
COPY server.py phrases.txt ./
# download the model into the image so the server starts without internet
RUN python -c "from vieneu import Vieneu; Vieneu()"
ENV PORT=7860 CACHE_DIR=/data/cache WARM_FILE=/app/phrases.txt
VOLUME /data
EXPOSE 7860
CMD ["python", "server.py"]

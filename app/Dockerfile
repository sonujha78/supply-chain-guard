FROM python:3.13-slim-bookworm

ARG APP_VERSION=1.0.0
ENV APP_VERSION=${APP_VERSION} \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

RUN groupadd --system --gid 10001 sg \
 && useradd --system --uid 10001 --gid sg --no-create-home --shell /usr/sbin/nologin sg

WORKDIR /app
COPY server.py /app/server.py

USER 10001:10001
EXPOSE 8080
CMD ["python", "/app/server.py"]

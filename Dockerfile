# Pinned by digest so the scanned base is exactly the base that ships.
FROM python:3.13-alpine@sha256:2dafa4c95926379dcc636436837cce19e084c7c42cf65f141e011529febca06e

# Take OS security fixes newer than the base image, and remove pip because the
# app needs no packages at runtime.
RUN apk upgrade --no-cache && python -m pip uninstall -y pip && adduser -D -H -u 10001 app

WORKDIR /srv
COPY app/ app/

USER 10001
EXPOSE 8080
HEALTHCHECK CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/healthz')"]
CMD ["python", "-m", "app.server"]

FROM nginx:1.30-alpine@sha256:83cc137be6094da4a311e2882a048eb15d463ff06250f4c05dd611d27468bdce

RUN apk upgrade --no-cache && \
    apk add --no-cache dpkg python3 zstd

COPY minecraft-version.txt /opt/mymine/minecraft-version.txt
COPY engineering/minecraft-version.txt /opt/mymine/engineering-version.txt
COPY landing/templates/ /opt/mymine/templates/
COPY landing/assets/ /usr/share/nginx/html/assets/
COPY landing/assets/favicon.svg landing/assets/favicon.ico /usr/share/nginx/html/
COPY landing/patch-launcher.py /opt/mymine/patch-launcher.py
COPY landing/launcher-version.sh /opt/mymine/launcher-version.sh
COPY landing/15-mymine-downloads.sh /docker-entrypoint.d/15-mymine-downloads.sh
COPY landing/20-mymine-env.sh /docker-entrypoint.d/20-mymine-env.sh
COPY landing/minecraft-status.py /opt/mymine/minecraft-status.py
COPY landing/30-mymine-status.sh /docker-entrypoint.d/30-mymine-status.sh
COPY landing/downloads/ /usr/share/nginx/html/downloads/
RUN chmod +x /opt/mymine/patch-launcher.py /docker-entrypoint.d/15-mymine-downloads.sh /docker-entrypoint.d/20-mymine-env.sh /docker-entrypoint.d/30-mymine-status.sh

LABEL org.opencontainers.image.title="MyMine Landing" \
      org.opencontainers.image.description="MyMine server landing and launcher downloads" \
      org.opencontainers.image.source="https://github.com/mirivlad/mymine"

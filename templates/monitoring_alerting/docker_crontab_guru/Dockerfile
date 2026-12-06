ARG ALPINE_VERSION=3.21
FROM alpine:${ALPINE_VERSION}

RUN apk add --no-cache \
  curl \
  bash \
  ca-certificates \
  dcron \
  tar

## Download and install cronitor
RUN curl -fsSL -o /tmp/cronitor.tar.gz https://cronitor.io/dl/linux_amd64.tar.gz && \
    tar -xzf /tmp/cronitor.tar.gz -C /usr/local/bin/ && \
    rm /tmp/cronitor.tar.gz && \
    chmod +x /usr/local/bin/cronitor

## Create spool dir for dashboard
RUN mkdir -p /var/spool/cron/crontabs && \
    chmod 755 /var/spool/cron/crontabs

EXPOSE 9000

## Configure dashboard auth at runtime, then start the dashboard
CMD ["sh", "-c", "cronitor configure --dash-username \"$DASHBOARD_USERNAME\" --dash-password \"$DASHBOARD_PASSWORD\" && exec cronitor dash --port 9000"]

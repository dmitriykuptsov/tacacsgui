FROM ubuntu:22.04 AS base
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y \
    && rm -rf /var/lib/apt/lists/*

FROM base AS tacacs
ARG TACACS_REV=f69cfa5942f767e30073c11ca5fcbd59e68e54db
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential ca-certificates git perl pkg-config \
        libbind-dev libc-ares-dev libcurl4-openssl-dev libevent-dev \
        libfreeradius-dev libgcrypt20-dev libldap2-dev libpam0g-dev \
        libpcre3-dev libpcre++-dev libpcre2-dev libradcli-dev libsctp-dev \
        libssl-dev zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /build
# The upstream repository contains both servers. Select the classic target
# explicitly because the GUI emits the original tac_plus configuration syntax.
RUN git init -q \
    && git fetch --depth=1 https://github.com/tacplus-ng/event-driven-servers.git "$TACACS_REV" \
    && git checkout -q --detach FETCH_HEAD \
    && ./configure tac_plus \
    && make && make install

FROM base
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates cron gunicorn mysql-client-core-8.0 mysql-server-core-8.0 \
        perl libauthen-pam-perl libio-pty-perl libnet-ldap-perl libnet-ssleay-perl \
        libc-ares2 libcurl4 libldap-2.5-0 libpam-runtime libpcre2-8-0 libradcli4 \
        libsctp1 libssl3 zlib1g procps psmisc \
        python3-apscheduler python3-flask python3-flask-sqlalchemy python3-flaskext.wtf python3-mysqldb \
    && rm -rf /var/lib/apt/lists/* \
    && (id mysql >/dev/null 2>&1 || useradd --system --home-dir /var/lib/mysql --shell /usr/sbin/nologin mysql) \
    && test -f /usr/lib/mysql/plugin/auth_socket.so \
    && python3 -c "from flask_wtf.csrf import CSRFProtect, CSRFError" \
    && command -v shasum && command -v killall
COPY --from=tacacs /usr/local/ /usr/local/
COPY --from=tacacs --chmod=0755 /build/tac_plus/extra/etc_init.d_tac_plus /etc/init.d/tac_plus
RUN ldconfig \
    && test -x /usr/local/sbin/tac_plus && test -x /etc/init.d/tac_plus \
    && test ! -e /usr/local/sbin/tac_plus-ng \
    && test -x /usr/local/lib/mavis/mavis_tacplus_passwd.pl \
    && /usr/local/sbin/tac_plus -P /usr/local/etc/mavis/sample/tac_plus.cfg
WORKDIR /opt/tacacsgui
COPY app/ ./app/
COPY database/schema.sql ./database/schema.sql
COPY deployment/container_config.py ./config.py
COPY --chmod=0755 deployment/deploy.sh deployment/healthcheck.sh deployment/synchronizer.sh ./deployment/
EXPOSE 8080 49/tcp
ENTRYPOINT ["/opt/tacacsgui/deployment/deploy.sh", "--container"]

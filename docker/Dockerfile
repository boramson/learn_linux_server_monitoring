FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ENV AGENT_HOME=/home/agent-admin/agent-app
ENV AGENT_PORT=15034
ENV AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files
ENV AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys/t_secret.key
ENV AGENT_LOG_DIR=/var/log/agent-app

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        acl \
        cron \
        curl \
        file \
        gzip \
        iproute2 \
        less \
        openssh-server \
        procps \
        sudo \
        ufw \
        vim \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd agent-common \
    && groupadd agent-core \
    && useradd -m -s /bin/bash agent-admin \
    && useradd -m -s /bin/bash agent-dev \
    && useradd -m -s /bin/bash agent-test \
    && usermod -aG agent-common,agent-core agent-admin \
    && usermod -aG agent-common,agent-core agent-dev \
    && usermod -aG agent-common agent-test \
    && echo 'agent-admin:agent1234' | chpasswd \
    && echo 'agent-dev:agent1234' | chpasswd \
    && echo 'agent-test:agent1234' | chpasswd

RUN mkdir -p \
        "$AGENT_HOME/bin" \
        "$AGENT_UPLOAD_DIR" \
        "$AGENT_HOME/api_keys" \
        "$AGENT_LOG_DIR" \
        /var/log/monitor/agent-app/archive \
        /run/sshd \
    && chown -R agent-admin:agent-common "$AGENT_HOME" \
    && chown -R agent-admin:agent-common "$AGENT_UPLOAD_DIR" \
    && chown -R agent-dev:agent-core "$AGENT_HOME/api_keys" "$AGENT_LOG_DIR" /var/log/monitor \
    && chmod 750 "$AGENT_HOME" \
    && chmod 770 "$AGENT_UPLOAD_DIR" \
    && chmod 770 "$AGENT_HOME/api_keys" "$AGENT_LOG_DIR" /var/log/monitor \
    && setfacl -m g:agent-common:rwx "$AGENT_UPLOAD_DIR" \
    && setfacl -m d:g:agent-common:rwx "$AGENT_UPLOAD_DIR" \
    && setfacl -m g:agent-core:rwx "$AGENT_HOME/api_keys" "$AGENT_LOG_DIR" /var/log/monitor \
    && setfacl -m d:g:agent-core:rwx "$AGENT_HOME/api_keys" "$AGENT_LOG_DIR" /var/log/monitor

COPY agent-app /home/agent-admin/agent-app/agent-app
COPY docker/scripts/start-services.sh /usr/local/bin/start-services.sh
COPY docker/scripts/monitor.sh /home/agent-admin/agent-app/bin/monitor.sh
COPY docker/scripts/report.sh /home/agent-admin/agent-app/bin/report.sh
COPY docker/scripts/archive_logs.sh /home/agent-admin/agent-app/bin/archive_logs.sh

RUN echo 'agent_api_key_test' > "$AGENT_KEY_PATH" \
    && chown agent-dev:agent-core "$AGENT_KEY_PATH" \
    && chmod 660 "$AGENT_KEY_PATH" \
    && chown agent-admin:agent-core "$AGENT_HOME/agent-app" \
    && chmod 775 "$AGENT_HOME/agent-app" \
    && chown agent-dev:agent-core "$AGENT_HOME/bin/monitor.sh" "$AGENT_HOME/bin/report.sh" "$AGENT_HOME/bin/archive_logs.sh" \
    && chmod 750 "$AGENT_HOME/bin/monitor.sh" "$AGENT_HOME/bin/report.sh" "$AGENT_HOME/bin/archive_logs.sh" \
    && chmod 755 /usr/local/bin/start-services.sh

RUN sed -i 's/^#\?Port .*/Port 20022/' /etc/ssh/sshd_config \
    && sed -i 's/^#\?PermitRootLogin .*/PermitRootLogin no/' /etc/ssh/sshd_config \
    && printf '%s\n' \
        'export AGENT_HOME=/home/agent-admin/agent-app' \
        'export AGENT_PORT=15034' \
        'export AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files' \
        'export AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys/t_secret.key' \
        'export AGENT_LOG_DIR=/var/log/agent-app' \
        > /etc/profile.d/agent-env.sh \
    && chmod 644 /etc/profile.d/agent-env.sh

RUN printf '%s\n' \
        '* * * * * . /etc/profile.d/agent-env.sh; /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron.log 2>&1' \
        > /tmp/agent-admin-cron \
    && crontab -u agent-admin /tmp/agent-admin-cron \
    && rm -f /tmp/agent-admin-cron

EXPOSE 20022 15034

CMD ["/usr/local/bin/start-services.sh"]

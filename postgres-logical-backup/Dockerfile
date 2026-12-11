FROM ubuntu:resolute
LABEL maintainer="Divyam Azad divyam@obmondo.com"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Upload providers to install, any of: s3 az gcs. The default keeps every
# provider; CI also builds an s3-only variant, tagged with an -s3 suffix.
ARG PROVIDERS="s3 az gcs"

# Only needed while building: removed again at the end of the same layer, so
# they never reach the image.
ARG BUILD_DEPS="curl gnupg lsb-release unzip gcc libffi-dev python3-pip python3-setuptools"

RUN apt-get update \
    && apt-get upgrade -y \
    && apt-get install --no-install-recommends -y ca-certificates pigz ${BUILD_DEPS} \
    && if [[ " ${PROVIDERS} " == *" az "* ]]; then \
        curl -sL https://aka.ms/InstallAzureCLIDeb | bash; \
    fi \
    && if [[ " ${PROVIDERS} " == *" s3 "* ]]; then \
        CPU_ARCHITECTURE=$([ "$(uname -m)" = "x86_64" ] && echo "x86_64" || echo "aarch64") \
        && curl -sSf "https://awscli.amazonaws.com/awscli-exe-linux-${CPU_ARCHITECTURE}.zip" -o /tmp/awscli.zip \
        && unzip -q /tmp/awscli.zip -d /tmp \
        && /tmp/aws/install \
        && rm -rf /tmp/awscli.zip /tmp/aws; \
    fi \
    && if [[ " ${PROVIDERS} " == *" gcs "* ]]; then \
        apt-get install --no-install-recommends -y python3 \
        && pip3 install --no-cache-dir --break-system-packages gsutil; \
    fi \
    && mkdir -p /etc/apt/keyrings \
    && curl --silent https://www.postgresql.org/media/keys/ACCC4CF8.asc | gpg --dearmor > /etc/apt/keyrings/pgdg.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/pgdg.gpg] http://apt.postgresql.org/pub/repos/apt/ $(lsb_release -cs)-pgdg main" > /etc/apt/sources.list.d/pgdg.list \
    && apt-get update \
    && apt-get install --no-install-recommends -y \
        postgresql-client-19 \
        postgresql-client-18 \
        postgresql-client-17 \
        postgresql-client-16 \
        postgresql-client-15 \
        postgresql-client-14 \
        postgresql-client-13 \
        postgresql-client-12 \
        postgresql-client-11 \
        postgresql-client-10 \
    && apt-get purge -y --auto-remove ${BUILD_DEPS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /root/.cache

# Fail the build if purging the build dependencies broke a provider's tool.
RUN pigz --version \
    && /usr/lib/postgresql/19/bin/pg_dump --version \
    && if [[ " ${PROVIDERS} " == *" s3 "* ]]; then aws --version; fi \
    && if [[ " ${PROVIDERS} " == *" az "* ]]; then az version --output none; fi \
    && if [[ " ${PROVIDERS} " == *" gcs "* ]]; then gsutil version; fi

COPY postgres-logical-backup/dump.sh /dump.sh

ENV PG_DIR=/usr/lib/postgresql

ENTRYPOINT ["/dump.sh"]

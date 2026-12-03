FROM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391

ARG MONGO_TOOLS_VERSION=100.20.1
ARG MONGO_TOOLS_SHA256=96a9c32b5ea4492a2533151f420e41d5b762559951a1ec916eb3a72886734021

# Runtime only: no compilers or -dev packages, everything python comes as wheels
RUN apt-get -y update && \
    apt-get -y upgrade && \
    apt-get -y install --no-install-recommends ca-certificates curl python3 python3-venv && \
    rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /tmp/mongodb-tools.deb \
      https://fastdl.mongodb.org/tools/db/mongodb-database-tools-ubuntu2404-x86_64-${MONGO_TOOLS_VERSION}.deb && \
    echo "${MONGO_TOOLS_SHA256}  /tmp/mongodb-tools.deb" | sha256sum -c - && \
    apt-get -y update && \
    apt-get -y install --no-install-recommends /tmp/mongodb-tools.deb && \
    rm -rf /tmp/mongodb-tools.deb /var/lib/apt/lists/*

RUN python3 -m venv /opt/venv && \
    /opt/venv/bin/pip install --no-cache-dir --upgrade pip && \
    /opt/venv/bin/pip install --no-cache-dir awscli==1.46.3 azure-cli==2.94.0 pymongo==4.20.2 'setuptools>=78.1.1'

RUN mkdir /backup /tiw

# Newer botocore sends CRC checksums by default, which some S3-compatible
# stores reject; keep the old behaviour of the aws-cli 1.22 this replaced
ENV PATH=/opt/venv/bin:$PATH \
    S3_PATH=mongodb \
    AWS_DEFAULT_REGION=us-east-1 \
    AWS_REQUEST_CHECKSUM_CALCULATION=when_required \
    AWS_RESPONSE_CHECKSUM_VALIDATION=when_required

COPY ./mongodb-backup/script/entrypoint.sh /usr/local/bin/entrypoint
COPY ./mongodb-backup/script/backup.sh /usr/local/bin/backup
COPY ./mongodb-backup/script/mongouri.py /usr/local/bin/mongouri

RUN chmod 775 /usr/local/bin/entrypoint /usr/local/bin/backup /usr/local/bin/mongouri

VOLUME /backup

CMD /usr/local/bin/entrypoint

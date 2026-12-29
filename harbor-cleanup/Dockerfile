FROM alpine:3.22
LABEL maintainer="Deepak Tiwari deepak@obmondo.com"

RUN apk add --no-cache curl jq

COPY ./harbor-cleanup/script/cleanup.sh /usr/local/bin/cleanup.sh
RUN chmod 755 /usr/local/bin/cleanup.sh

USER 10001:10001

ENTRYPOINT ["/usr/local/bin/cleanup.sh"]

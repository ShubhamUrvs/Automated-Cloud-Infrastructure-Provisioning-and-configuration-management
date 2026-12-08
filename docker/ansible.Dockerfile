FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive \
    ANSIBLE_CONFIG=/workspace/ansible/ansible.cfg

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ansible \
       openssh-client \
       ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY ansible/requirements.yml /tmp/requirements.yml
RUN ansible-galaxy collection install -r /tmp/requirements.yml \
    && rm -f /tmp/requirements.yml

COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

WORKDIR /workspace/ansible
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

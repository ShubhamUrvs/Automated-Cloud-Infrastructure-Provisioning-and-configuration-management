FROM ubuntu:24.04

LABEL org.opencontainers.image.title="int333-ansible" \
      org.opencontainers.image.description="Dockerized Ansible control node for Azure infrastructure configuration and Nagios monitoring"

ENV DEBIAN_FRONTEND=noninteractive \
    ANSIBLE_CONFIG=/workspace/ansible/ansible.cfg \
    ANSIBLE_COLLECTIONS_PATH=/usr/share/ansible/collections \
    PYTHONUNBUFFERED=1

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ansible \
       openssh-client \
       ca-certificates \
       python3-passlib \
       python3-jmespath \
       curl \
       iputils-ping \
       sshpass \
    && rm -rf /var/lib/apt/lists/*

COPY ansible/requirements.yml /tmp/requirements.yml
RUN mkdir -p /usr/share/ansible/collections \
    && ansible-galaxy collection install -r /tmp/requirements.yml -p /usr/share/ansible/collections \
    && rm -f /tmp/requirements.yml

COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/entrypoint.sh \
    && chmod 0755 /usr/local/bin/entrypoint.sh

WORKDIR /workspace/ansible
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["ansible-playbook", "--version"]

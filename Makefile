# ==============================================================================
# Makefile for INT333 Azure DevOps Project (Linux / WSL)
# ==============================================================================
# Note: None of these targets auto-approve billable Azure changes.

SHELL := /usr/bin/env bash

.PHONY: help preflight fmt validate plan deploy verify destroy ansible-syntax ansible-ping

help:
	@echo "Available targets:"
	@echo "  make preflight       - Check CLI tools, Azure login, fmt, init, and validate"
	@echo "  make fmt             - Check Terraform formatting"
	@echo "  make validate        - Validate Terraform configuration"
	@echo "  make plan            - Preview Terraform execution plan (no changes made)"
	@echo "  make deploy          - Run full workflow with explicit approval before apply"
	@echo "  make ansible-syntax  - Check Ansible playbook syntax"
	@echo "  make ansible-ping    - Test SSH connectivity to provisioned VMs"
	@echo "  make verify          - Verify Nginx, NRPE, and Nagios health"
	@echo "  make destroy         - Preview destroy plan and confirm before cleanup"

preflight:
	./scripts/preflight.sh

fmt:
	cd terraform && terraform fmt -check -diff

validate:
	cd terraform && terraform init -backend=false && terraform validate

plan:
	cd terraform && terraform plan

deploy:
	./scripts/deploy.sh

ansible-syntax:
	cd ansible && ansible-playbook --syntax-check -i $$(test -f inventory/hosts.ini && echo inventory/hosts.ini || echo inventory/hosts.example.ini) playbooks/site.yml

ansible-ping:
	cd ansible && ansible all -i inventory/hosts.ini -m ping

verify:
	./scripts/verify.sh

destroy:
	./scripts/destroy.sh

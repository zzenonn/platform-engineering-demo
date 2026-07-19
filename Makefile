# Platform Engineering IDP - Policy Scanning & Validation Makefile
# Usage: make <target>

SHELL := /bin/bash
.PHONY: validate scan-checkov scan-tfsec scan-opa test-opa scan-all lint help

CATALOG_DIR := catalog
BLUEPRINTS := $(wildcard $(CATALOG_DIR)/*)
CHECKOV_CONFIG := policies/checkov/.checkov.yaml
TFSEC_CUSTOM_RULES := policies/tfsec/platform_rules.yaml
OPA_POLICY_DIR := policies/opa

# Colors for output
GREEN  := \033[0;32m
YELLOW := \033[0;33m
RED    := \033[0;31m
NC     := \033[0m # No Color

help: ## Show this help message
	@echo "Platform Engineering IDP - Available targets:"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(GREEN)%-20s$(NC) %s\n", $$1, $$2}'
	@echo ""
	@echo "Blueprints discovered:"
	@for bp in $(BLUEPRINTS); do echo "  - $$bp"; done

##############################################################################
# Validation
##############################################################################

validate: ## Run terraform fmt -check and terraform validate on all blueprints
	@echo "$(GREEN)=== Running Terraform Validation ===$(NC)"
	@exit_code=0; \
	for blueprint in $(BLUEPRINTS); do \
		if [ -d "$$blueprint" ] && ls "$$blueprint"/*.tf >/dev/null 2>&1; then \
			echo "$(YELLOW)--- Checking $$blueprint ---$(NC)"; \
			echo "  Checking format..."; \
			terraform -chdir="$$blueprint" fmt -check -recursive || exit_code=1; \
			echo "  Initializing..."; \
			terraform -chdir="$$blueprint" init -backend=false -input=false >/dev/null 2>&1; \
			echo "  Validating..."; \
			terraform -chdir="$$blueprint" validate || exit_code=1; \
			echo ""; \
		fi; \
	done; \
	if [ $$exit_code -eq 0 ]; then \
		echo "$(GREEN)=== All blueprints passed validation ===$(NC)"; \
	else \
		echo "$(RED)=== Some blueprints failed validation ===$(NC)"; \
	fi; \
	exit $$exit_code

##############################################################################
# Checkov
##############################################################################

scan-checkov: ## Run checkov against all blueprints
	@echo "$(GREEN)=== Running Checkov Policy Scan ===$(NC)"
	@mkdir -p reports/checkov
	@exit_code=0; \
	for blueprint in $(BLUEPRINTS); do \
		if [ -d "$$blueprint" ] && ls "$$blueprint"/*.tf >/dev/null 2>&1; then \
			echo "$(YELLOW)--- Scanning $$blueprint ---$(NC)"; \
			checkov \
				--config-file $(CHECKOV_CONFIG) \
				--directory "$$blueprint" \
				--output cli \
				--output junitxml \
				--output-file-path "reports/checkov" \
				--soft-fail || exit_code=1; \
			echo ""; \
		fi; \
	done; \
	if [ $$exit_code -eq 0 ]; then \
		echo "$(GREEN)=== Checkov scan complete ===$(NC)"; \
	else \
		echo "$(RED)=== Checkov found issues ===$(NC)"; \
	fi; \
	exit $$exit_code

##############################################################################
# TFSec
##############################################################################

scan-tfsec: ## Run tfsec against all blueprints
	@echo "$(GREEN)=== Running TFSec Security Scan ===$(NC)"
	@mkdir -p reports/tfsec
	@exit_code=0; \
	for blueprint in $(BLUEPRINTS); do \
		if [ -d "$$blueprint" ] && ls "$$blueprint"/*.tf >/dev/null 2>&1; then \
			echo "$(YELLOW)--- Scanning $$blueprint ---$(NC)"; \
			tfsec "$$blueprint" \
				--custom-check-dir policies/tfsec \
				--format text \
				--soft-fail \
				2>&1 | tee "reports/tfsec/$$(basename $$blueprint).txt" || exit_code=1; \
			echo ""; \
		fi; \
	done; \
	if [ $$exit_code -eq 0 ]; then \
		echo "$(GREEN)=== TFSec scan complete ===$(NC)"; \
	else \
		echo "$(RED)=== TFSec found issues ===$(NC)"; \
	fi; \
	exit $$exit_code

##############################################################################
# OPA
##############################################################################

test-opa: ## Run OPA policy unit tests (opa test)
	@echo "$(GREEN)=== Running OPA Policy Unit Tests ===$(NC)"
	opa test $(OPA_POLICY_DIR) -v

scan-opa: ## Run OPA eval against all blueprints
	@echo "$(GREEN)=== Running OPA Policy Evaluation ===$(NC)"
	@mkdir -p reports/opa
	@if [ ! -d "$(OPA_POLICY_DIR)" ]; then \
		echo "$(RED)OPA policy directory $(OPA_POLICY_DIR) not found. Skipping.$(NC)"; \
		exit 0; \
	fi; \
	exit_code=0; \
	for blueprint in $(BLUEPRINTS); do \
		if [ -d "$$blueprint" ] && ls "$$blueprint"/*.tf >/dev/null 2>&1; then \
			echo "$(YELLOW)--- Evaluating $$blueprint ---$(NC)"; \
			echo "  Generating Terraform plan JSON..."; \
			terraform -chdir="$$blueprint" init -backend=false -input=false >/dev/null 2>&1; \
			terraform -chdir="$$blueprint" plan -out=tfplan.bin -input=false >/dev/null 2>&1 && \
			terraform -chdir="$$blueprint" show -json tfplan.bin > "$$blueprint/tfplan.json" 2>/dev/null; \
			if [ -f "$$blueprint/tfplan.json" ]; then \
				echo "  Running OPA evaluation..."; \
				opa eval \
					--data $(OPA_POLICY_DIR) \
					--input "$$blueprint/tfplan.json" \
					--format pretty \
					"data.platform.deny" \
					2>&1 | tee "reports/opa/$$(basename $$blueprint).txt" || exit_code=1; \
				rm -f "$$blueprint/tfplan.bin" "$$blueprint/tfplan.json"; \
			else \
				echo "  $(YELLOW)Skipping OPA eval - could not generate plan (likely needs AWS credentials)$(NC)"; \
			fi; \
			echo ""; \
		fi; \
	done; \
	if [ $$exit_code -eq 0 ]; then \
		echo "$(GREEN)=== OPA evaluation complete ===$(NC)"; \
	else \
		echo "$(RED)=== OPA found policy violations ===$(NC)"; \
	fi; \
	exit $$exit_code

##############################################################################
# Combined
##############################################################################

scan-all: validate test-opa scan-checkov scan-tfsec scan-opa ## Run all scans (validate + opa tests + checkov + tfsec + opa eval)
	@echo "$(GREEN)=== All scans complete ===$(NC)"

##############################################################################
# Lint
##############################################################################

lint: ## Run terraform fmt on all blueprints (auto-fix formatting)
	@echo "$(GREEN)=== Running Terraform Format (auto-fix) ===$(NC)"
	@for blueprint in $(BLUEPRINTS); do \
		if [ -d "$$blueprint" ] && ls "$$blueprint"/*.tf >/dev/null 2>&1; then \
			echo "$(YELLOW)--- Formatting $$blueprint ---$(NC)"; \
			terraform -chdir="$$blueprint" fmt -recursive; \
		fi; \
	done
	@echo "$(GREEN)=== Formatting complete ===$(NC)"

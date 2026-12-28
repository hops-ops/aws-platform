SHELL := /bin/bash
.SHELLFLAGS := -o pipefail -c

PACKAGE ?= aws-platform
XRD_DIR := apis/platforms
COMPOSITION := $(XRD_DIR)/composition.yaml
DEFINITION := $(XRD_DIR)/definition.yaml
EXAMPLE_DEFAULT := examples/platforms/standard.yaml
RENDER_TESTS := $(wildcard tests/test-*)
E2E_TESTS := $(wildcard tests/e2etest-*)

# Examples list - mirrors GitHub Actions workflow
# Format: example_path::observed_resources_path (observed_resources_path is optional)
EXAMPLES := \
    examples/platforms/minimal.yaml:: \
    examples/platforms/standard.yaml:: \
    examples/platforms/karpenter.yaml:: \
    examples/platforms/standard.yaml::examples/test/mocks/observed-resources/standard/steps/1/ \
    examples/platforms/karpenter.yaml::examples/test/mocks/observed-resources/karpenter/steps/1/

clean:
	rm -rf _output
	rm -rf .up

build:
	up project build

# Render all examples
render\:all:
	@failed=0; \
	for entry in $(EXAMPLES); do \
		example=$${entry%%::*}; \
		observed=$${entry#*::}; \
		if [ -n "$$observed" ]; then \
			echo "=== Rendering $$example with observed-resources $$observed ==="; \
			up composition render --timeout=5m --xrd=$(DEFINITION) $(COMPOSITION) $$example --observed-resources=$$observed || failed=1; \
		else \
			echo "=== Rendering $$example ==="; \
			up composition render --timeout=5m --xrd=$(DEFINITION) $(COMPOSITION) $$example || failed=1; \
		fi; \
		echo ""; \
	done; \
	exit $$failed

# Validate all examples
validate\:all:
	@failed=0; \
	for entry in $(EXAMPLES); do \
		example=$${entry%%::*}; \
		observed=$${entry#*::}; \
		echo "=== Validating $$example against XRD ==="; \
		crossplane beta validate $$example $(XRD_DIR) || failed=1; \
		if [ -n "$$observed" ]; then \
			echo "=== Validating $$example with observed-resources $$observed ==="; \
			up composition render --timeout=5m --xrd=$(DEFINITION) $(COMPOSITION) $$example \
				--observed-resources=$$observed --include-full-xr --quiet | \
				crossplane beta validate $(XRD_DIR) - || failed=1; \
		else \
			echo "=== Validating $$example ==="; \
			up composition render --timeout=5m --xrd=$(DEFINITION) $(COMPOSITION) $$example \
				--include-full-xr --quiet | \
				crossplane beta validate $(XRD_DIR) - || failed=1; \
		fi; \
		echo ""; \
	done; \
	exit $$failed

# Shorthand aliases
.PHONY: render validate
render: ; @$(MAKE) 'render:all'
validate: ; @$(MAKE) 'validate:all'

# Single example render
render\:%:
	@example="examples/platforms/$*.yaml"; \
	if [ -f "$$example" ]; then \
		echo "=== Rendering $$example ==="; \
		up composition render --timeout=5m --xrd=$(DEFINITION) $(COMPOSITION) $$example; \
	else \
		echo "Example $$example not found"; \
		exit 1; \
	fi

# Single example validate
validate\:%:
	@example="examples/platforms/$*.yaml"; \
	if [ -f "$$example" ]; then \
		echo "=== Validating $$example ==="; \
		up composition render --timeout=5m --xrd=$(DEFINITION) $(COMPOSITION) $$example \
			--include-full-xr --quiet | \
			crossplane beta validate $(XRD_DIR) -; \
	else \
		echo "Example $$example not found"; \
		exit 1; \
	fi

test:
	up test run $(RENDER_TESTS)

e2e:
	up test run $(E2E_TESTS) --e2e

publish:
	@if [ -z "$(tag)" ]; then echo "Error: tag is not set. Usage: make publish tag=<version>"; exit 1; fi
	up project build --push --tag $(tag)

generate-definitions:
	up xrd generate $(EXAMPLE_DEFAULT)

generate-function:
	up function generate --language=go-templating render $(COMPOSITION)

VENV := .venv
ANSIBLE_LIB_DIR := $(VENV)/ansible_lib
MOLECULE := $(VENV)/bin/molecule
ANSIBLE_GALAXY := $(VENV)/bin/ansible-galaxy
PIP := $(VENV)/bin/pip
SCENARIO := default

# Pip options (e.g. PIP_EXTRA_ARGS="--proxy http://proxy:8080")
PIP_EXTRA_ARGS ?=

.PHONY: setup venv install collections vagrant_mod test destroy converge verify syntax lint clean

setup: venv install collections vagrant_mod

venv:
	@if [ ! -d "$(VENV)" ]; then \
		echo ">>> Creating virtual environment..."; \
		python3 -m venv $(VENV); \
	else \
		echo ">>> Virtual environment already exists."; \
	fi

install: venv
	@echo ">>> Installing Python packages (PIP_EXTRA_ARGS=$(PIP_EXTRA_ARGS))..."
	$(PIP) install $(PIP_EXTRA_ARGS) "molecule-plugins[vagrant]" ansible-lint
	@echo ">>> Python packages installed."

collections: install
	@echo ">>> Installing Ansible collections..."
	$(ANSIBLE_GALAXY) collection install community.general ansible.posix
	@echo ">>> Ansible collections installed."

vagrant_mod: collections
	@PY_TAG=$$($(VENV)/bin/python3 -c "import sys; print(f'python{sys.version_info.major}.{sys.version_info.minor}')"); \
	MOD_SRC="lib/$$PY_TAG/site-packages/molecule_plugins/vagrant/modules"; \
	ABS_SRC="$(VENV)/$$MOD_SRC"; \
	if [ -d "$$ABS_SRC" ]; then \
		rm -f "$(ANSIBLE_LIB_DIR)"; \
		ln -sf "$$MOD_SRC" "$(ANSIBLE_LIB_DIR)"; \
		echo ">>> Linked molecule vagrant modules"; \
	else \
		echo ">>> ERROR: vagrant modules not found at $$ABS_SRC"; \
		exit 1; \
	fi

MOLECULE_RUN = \
	MOLECULE_PYTHON="$$(pwd)/$(VENV)/bin/python3" \
	ANSIBLE_LIBRARY="$$(pwd)/$(ANSIBLE_LIB_DIR)" \
	$(MOLECULE)

test: setup
	$(MOLECULE_RUN) test -s $(SCENARIO)

destroy: setup
	$(MOLECULE_RUN) destroy -s $(SCENARIO)

converge: setup
	$(MOLECULE_RUN) converge -s $(SCENARIO)

verify: setup
	$(MOLECULE_RUN) verify -s $(SCENARIO)

syntax: setup
	$(MOLECULE_RUN) syntax -s $(SCENARIO)

lint:
	ansible-lint molecule/default/

clean:
	rm -rf $(VENV)

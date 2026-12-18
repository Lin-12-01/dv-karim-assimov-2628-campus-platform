.PHONY: venv test lint fmt build up down logs tf-state tf-foundation tf-platform tf-fmt secrets kube tf-destroy-platform drills

venv:
	python3.12 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt

test:
	.venv/bin/pytest -q

lint:
	.venv/bin/ruff check . && .venv/bin/ruff format --check .

fmt:
	.venv/bin/ruff format . && .venv/bin/ruff check --fix .

build:
	docker build -t campus-app:dev .

up:
	docker compose up --build -d

down:
	docker compose down

logs:
	docker compose logs -f app

# ---------- infrastructure ----------
tf-state:
	./infra/bootstrap-state.sh dv-karim-assimov-2628

tf-fmt:
	terraform fmt -recursive infra

tf-foundation:
	terraform -chdir=infra/foundation init -input=false && terraform -chdir=infra/foundation apply

tf-platform:
	terraform -chdir=infra/platform init -input=false && terraform -chdir=infra/platform apply

secrets:
	./ops/set-secrets.sh

kube:
	./ops/kube.sh start

# reproducibility proof: destroy the platform layer (network + VMs + k3s) and apply it again
tf-destroy-platform:
	terraform -chdir=infra/platform destroy

drills:
	@echo "./ops/drills/node-drain.sh | ./ops/drills/rolling-update.sh | ./ops/drills/hpa-load.sh | ./ops/rotate-app-rw.sh"

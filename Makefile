.PHONY: setup up down dbt test logs status clean check-gold-domains

COMPOSE = docker compose
COMPOSE_INIT = $(COMPOSE) --profile init
DBT_PROJECT = /home/frappe/dbt_project
SITE_NAME ?= konsolidat.local

# ---------- Setup ----------

setup: ## Copy .env.example → .env (if missing), build images
	@test -f .env || (cp .env.example .env && echo "Created .env from .env.example — edit it with your credentials")
	$(COMPOSE_INIT) build

# ---------- Lifecycle ----------

up: ## Bring up the full stack: deploy.sh (images, site, services, dbt build at the site's declaration)
	./deploy.sh

down: ## Stop all services
	$(COMPOSE_INIT) down

# ---------- dbt ----------

dbt: ## dbt build at the site's declaration (konsol#167): the --vars konsol prints; never at the product defaults
	@VARS="$$($(COMPOSE) exec -T frappe_backend bash -lc 'cd /home/frappe/frappe-bench && bench --site $(SITE_NAME) execute konsol.dbt_config.print_site_dbt_vars' | tail -n 1)"; \
	test -n "$$VARS" || { echo "ERROR: konsol printed no dbt vars for $(SITE_NAME); not building at the product defaults" >&2; exit 1; }; \
	$(COMPOSE) --profile setup run --rm dbt_init build --profiles-dir $(DBT_PROJECT) --project-dir $(DBT_PROJECT) --vars "$$VARS"

check-gold-domains: ## Assert every gold model carries a known Build Governance domain
	python scripts/check_gold_domains.py dbt_project/dbt_project.yml

# ---------- Monitoring ----------

test: ## Run health checks on all services
	@bash scripts/healthcheck.sh

status: ## Show status of all containers
	$(COMPOSE) ps

logs: ## Tail logs from all services
	$(COMPOSE) logs -f --tail=50

# ---------- Cleanup ----------

clean: ## Remove all containers, volumes, and orphans
	$(COMPOSE_INIT) down -v --remove-orphans

# ---------- Help ----------

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-15s\033[0m %s\n", $$1, $$2}'


.DEFAULT_GOAL := help
.RECIPEPREFIX := >

PS := powershell -NoProfile -ExecutionPolicy Bypass -File
REVISION ?= main

.PHONY: help up status test test-full repair destroy rebuild images

help:
> @echo ML Platform as Code
> @echo ==========================
> @echo make up          - Bootstrap the platform
> @echo make status      - Display platform status
> @echo make test        - Run baseline tests
> @echo make test-full   - Include ApplicationSet check
> @echo make repair      - Run network recovery
> @echo make destroy     - Preview destruction
> @echo make rebuild     - Preview reconstruction

up:
> $(PS) scripts/up.ps1 -Revision "$(REVISION)"

status:
> kubectl --kubeconfig infra/cluster.kubeconfig get nodes
> kubectl --kubeconfig infra/cluster.kubeconfig -n argocd get applications

test:
> $(PS) scripts/test.ps1

test-full:
> $(PS) scripts/test.ps1 -RequireApplicationSet

repair:
> $(PS) scripts/repair-network.ps1

destroy:
> $(PS) scripts/destroy.ps1

rebuild:
> $(PS) scripts/rebuild.ps1 -Revision "$(REVISION)"

images:
> $(PS) scripts/load-images.ps1

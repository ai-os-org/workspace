# INDEX_REPO: .github, or .github-private if the repo list is sensitive
INDEX_REPO ?= .github
.PHONY: index smoke
index:
	gh api -H "Accept: application/vnd.github.raw" repos/ai-os-org/$(INDEX_REPO)/contents/REPOSITORY.md > REPOS.md.tmp && mv REPOS.md.tmp REPOS.md

# Human smoke test of the stack (agents use /factory:feature-verify)
smoke:
	docker compose up --build --wait --wait-timeout 300
	docker compose --profile e2e run --rm --build e2e
	docker compose --profile e2e down -v

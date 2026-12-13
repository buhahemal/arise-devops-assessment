# Offline checks (Layer 1). No AWS account needed.
ROOTS := task1-ec2/modules/ec2-fleet task1-ec2 task2-backend/bootstrap \
         task2-backend/lock-demo task3-iam/account-a task3-iam/account-b task4-ci-policy task5-bugfix

.PHONY: check fmt validate test guards preflight-coverage preflight lint secrets
check: fmt validate test guards preflight-coverage lint secrets

fmt:
	terraform fmt -check -recursive

validate:
	@for d in $(ROOTS); do \
	  echo "== validate $$d"; \
	  terraform -chdir=$$d init -backend=false -input=false >/dev/null && \
	  terraform -chdir=$$d validate || exit 1; \
	done

test:
	@for d in $(ROOTS); do \
	  if [ -d $$d/tests ]; then echo "== test $$d"; terraform -chdir=$$d test || exit 1; fi; \
	done

# terraform test cannot see lifecycle meta-arguments, so assert the db-01 guards textually.
guards:
	@test "$$(grep -Ec '^[[:space:]]*prevent_destroy[[:space:]]*=[[:space:]]*true' task1-ec2/modules/ec2-fleet/main.tf)" = 1
	@test "$$(grep -Ec '^[[:space:]]*disable_api_termination[[:space:]]*=[[:space:]]*true' task1-ec2/modules/ec2-fleet/main.tf)" = 1
	@echo "guards: prevent_destroy and disable_api_termination present once, on the protected block"

# Every resource type used must have its required IAM actions declared for the preflight.
preflight-coverage:
	scripts/preflight-coverage.sh

# Real-AWS permission check, run BEFORE any apply:  make preflight PROFILE=arise-a TASKS="task1 task2 task3a"
preflight:
	scripts/preflight.sh $(PROFILE) $(TASKS)

lint:
	checkov -d . --framework terraform --quiet --compact

secrets:
	@! grep -rIE --exclude-dir=.git --exclude-dir=.terraform --exclude=Makefile \
	  'AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY|aws_secret_access_key' . \
	  && echo "secrets: no hits"

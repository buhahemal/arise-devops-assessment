# Offline checks (Layer 1). No AWS account needed.
ROOTS := task1-ec2/modules/ec2-fleet task1-ec2 task2-backend/bootstrap \
         task2-backend/lock-demo task3-iam/account-a task3-iam/account-b task4-ci-policy task5-bugfix

.PHONY: check fmt validate test lint secrets
check: fmt validate test lint secrets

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

lint:
	checkov -d . --framework terraform --quiet --compact

secrets:
	@! grep -rIE --exclude-dir=.git --exclude-dir=.terraform --exclude=Makefile \
	  'AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY|aws_secret_access_key' . \
	  && echo "secrets: no hits"

set positional-arguments

# Justfile for process-dcm

# Show available commands
list:
    @just --list

# Type check the project with ty
type-check:
    uv run ty check .

# Type check with concise output (one diagnostic per line)
type-check-concise:
    uv run ty check --output-format=concise .

# Type check in watch mode (rechecks on file changes)
type-check-watch:
    uv run ty check --watch .

# Run the formatting, linting, type checking and dependency audit commands
qa:
    uv run ruff format .
    uv run ruff check . --fix
    uv run ty check .
    uv run --no-project scripts/quarantine.py audit

# Check formatting, linting, type checking and the dependency audit (no fixes, for CI)
ci:
    uv run ruff format --check .
    uv run ruff check .
    uv run ty check .
    uv run --no-project scripts/quarantine.py audit

# Check dependency licenses
license-check:
    uv run licensecheck --format markdown --show-only-failing --ignore-packages certifi cookiecutter

# Run the formatting, linting, type checking and tests commands
qa-all:
    just qa
    just test

# Upgrade the project library and build it, with the quarantine exceptions shared by every Eye2Gene project; drops audit exceptions that cover nothing any more. `just up` moves every package, `just up <package>...` only those named
up *PACKAGES:
    @if [ "$#" -eq 0 ]; then echo "Upgrading every package"; else echo "Upgrading only: $*"; fi
    uv run --no-project scripts/quarantine.py sync
    @if [ "$#" -eq 0 ]; then set -- -U; else for name in "$@"; do set -- "$@" -P "$name"; shift; done; fi; set -x; uv lock --exclude-newer "7 days" "$@"
    uv run --no-project scripts/quarantine.py check
    uv run --no-project scripts/quarantine.py audit --prune
    uv sync --exclude-newer "7 days" --all-extras
    just build

# Let a security fix in before its 7-day quarantine ends, for every Eye2Gene project: opens a PR to e2g-workflows; once it is merged, `just up`. Name the version when uv audit names no fix; `--advisory <ID or reason>` when it reports nothing for the package
allow PACKAGE *ARGS:
    uv run --no-project scripts/quarantine.py allow "$@"

# The two hooks of python-ci.yml (e2g-workflows), run in CI only when defined: `ci-setup` in the test job once the
# project is installed, before the tests (GH_TOKEN is set), and `ci-check` in the build job after `just build`.
# Uncomment and fill in what the tests or the built wheels need there; the same recipes run locally. What the runner
# itself must provide (submodules, LFS, Debian packages, bun) are inputs of the workflow: see .github/workflows/ci.yml.
# ci-setup:
#     grep -qs '^[[:space:]]*\[profile ucl\]' ~/.aws/config || { mkdir -p ~/.aws && printf '\n[profile ucl]\nregion = eu-west-2\n' >> ~/.aws/config; }
# ci-check:
#     uv run just smoke

# Run all the tests, but allow for arguments to be passed. Coverage is measured on src/ and tests/, so the report
# lists test code that never ran, but the floor (fail_under in pyproject.toml) applies to src/ alone
test *ARGS:
    @echo "Running with arg: $*"
    uv run pytest "$@"
    uv run coverage xml --include='src/*' --fail-under=0 -q
    @total=$(uv run coverage report --include='src/*' --format=total); rc=$?; echo "src/ coverage: $total% (floor: fail_under in pyproject.toml)"; exit $rc

# Run all the tests, but on failure, drop into the debugger (sequential: -n0 required for pdb)
pdb *ARGS:
    @echo "Running with arg: $*"
    uv run pytest --pdb --maxfail=10 -n0 "$@"

# Build the project, useful for checking that packaging is correct
build:
    rm -rf build
    rm -rf dist
    uv build

# remove all build, test, coverage and Python artifacts
clean:
    just clean-build
    just clean-pyc
    just clean-test

# remove build artifacts
clean-build:
    rm -fr build/
    rm -fr dist/
    rm -fr .eggs/
    find . -name '*.egg-info' -exec rm -fr {} +
    find . -name '*.egg' -exec rm -f {} +

# remove Python file artifacts
clean-pyc:
    find . -name '*.pyc' -exec rm -f {} +
    find . -name '*.pyo' -exec rm -f {} +
    find . -name '*~' -exec rm -f {} +
    find . -name '__pycache__' -exec rm -fr {} +

# remove test and coverage artifacts
clean-test:
    rm -f .coverage
    rm -f .coverage.*
    rm -fr htmlcov/
    rm -fr .pytest_cache

# The lookup runs uv, which syncs the project first: it stays in this recipe, as just evaluates every top-level
# assignment before any recipe, whether it uses it or not

# Print the current version of the project
version:
    @version=$(uv run python -c 'import importlib.metadata as m; print(next((d.version for d in m.distributions() if d.metadata["Name"].lower()=="process-dcm"), "0.0.0.dev0"))') && echo "Current version is $version"

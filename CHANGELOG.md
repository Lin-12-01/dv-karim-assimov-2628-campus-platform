# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions: [SemVer](https://semver.org/).

## [Unreleased]

### Added
- CI security gates on every PR, all required to merge: gitleaks (full history),
  pip-audit, Trivy image scan (fails on fixable HIGH/CRITICAL), Trivy IaC scan,
  password-policy job (`ops/check-password-policy.sh`) using the variant's examples.
- Personal variant `dv-karim-assimov-2628` applied: theme "IT helpdesk tickets",
  tickets have `priority` and `status`, `/api/tickets` alias of `/api/items`.
- `variant.env` as the single source of truth and `tests/test_variant.py` guard.
- Password policy switch `PASSWORD_REQUIRE_SYMBOL` (variant: min length 14, symbol not required).

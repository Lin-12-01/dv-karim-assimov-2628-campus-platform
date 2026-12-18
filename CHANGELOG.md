# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions: [SemVer](https://semver.org/).

## [Unreleased]

### Added
- Personal variant `dv-karim-assimov-2628` applied: theme "IT helpdesk tickets",
  tickets have `priority` and `status`, `/api/tickets` alias of `/api/items`.
- `variant.env` as the single source of truth and `tests/test_variant.py` guard.
- Password policy switch `PASSWORD_REQUIRE_SYMBOL` (variant: min length 14, symbol not required).

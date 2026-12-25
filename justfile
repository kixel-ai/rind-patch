#!/usr/bin/env just --justfile

# Using Just: https://github.com/casey/just?tab=readme-ov-file#installation

# List all of the available commands.
default:
	just --list

# Run what CI runs: lints, feature and target checks, and real consumers of each shim.
ci:
	sh/check.sh

# Compare the shims' features and versions with the latest crates.io releases. Upstream can fail it with no change here, so `ci` leaves it out.
drift:
	sh/drift.sh

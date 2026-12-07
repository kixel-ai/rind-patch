#!/usr/bin/env just --justfile

# Using Just: https://github.com/casey/just?tab=readme-ov-file#installation

# List all of the available commands.
default:
	just --list

# Run what CI runs: formatting, linting, and the FIPS rejection check.
ci:
	cargo fmt --all --check
	sh .github/check-shims.sh

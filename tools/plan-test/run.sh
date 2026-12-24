#!/bin/bash
# Is the Timeline's plan the same as the website's? Needs only Xcode's command line tools.
set -e
cd "$(dirname "$0")"
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
swiftc -o "$out/plan-test" main.swift ../../SOR/Model/SeasonPlan.swift
"$out/plan-test" plan.expected

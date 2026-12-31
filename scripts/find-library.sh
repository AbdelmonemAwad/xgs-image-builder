#!/bin/sh
#-
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 Abdelmonem Awad <eg2@live.com>
# Origin: xgs-image-builder (https://github.com/AbdelmonemAwad/xgs-image-builder). These lines bind
# every copy of this file and every work made from it or from any part of it, whole or in excerpt: a
# port, a translation into any human or programming language, a rewording, a restructuring or a
# rewrite, and anything an automated system - a machine-learning model, a code or text generator -
# produces with this file or any part of it as its input. Each such work keeps these lines and the
# BSD-2-Clause licence text, as the licence's first condition requires. Removing, shortening or
# rewording these lines, or presenting such a work without them, infringes the author's copyright.
#
# Name os-xgs-npu's module library for an image: the newest published one - and for a release whose own
# library is still being made, that one, waited for.
#
# os-xgs-npu makes a library from each release as it is published (its kernel-modules.yml): eight
# minutes, with the signature. The ready-made images of a release start at the same moment. Read then,
# the newest library is the one of the release before, built from other driver sources, and the
# appliance takes no module of it: images-v0.2.0-alpha.6 carries 0.2.0-alpha.5's, and builds its
# driver at the first boot instead.
#
# A release that changed nothing in the drivers gets no library: its run ends in seconds with nothing
# to publish, and the newest there is holds for it.
#
# Usage: find-library.sh [<release tag>]
# Prints the library's tag, or nothing when none is published. What it waits for is said on stderr. It
# never stops a build: without an answer it names the newest there is, and the appliance builds from
# the sources what it cannot take.

set -eu

TAG=${1:-}
PROJECT=repos/AbdelmonemAwad/os-xgs-npu
# A look every PAUSE seconds, ROUNDS of them at most: half an hour. Of those, no more than STARTING
# with no run of the release's to be seen, and no more than SIGNING after its run has ended.
: "${PAUSE:=30}" "${ROUNDS:=60}" "${STARTING:=10}" "${SIGNING:=20}"

say() { echo "module library: $*" >&2; }

newest() {
    gh api "${PROJECT}/releases?per_page=100" --jq \
        '[.[] | select(.draft | not) | .tag_name | select(test("^modules-[0-9]{8}T[0-9]{6}Z$"))] | sort | last // ""' || true
}

# modules-20261229T190932Z and 2026-12-29T19:09:14Z, as two numbers that compare
digits() { printf '%s' "$1" | tr -cd '0-9'; }

# Where the run that makes this release's library is: none (not there yet), running, nothing (no kernel
# to build, so nothing to publish), signing (published by it as a draft, its signature to come), failed.
making() {
    run=$(gh api "${PROJECT}/actions/workflows/kernel-modules.yml/runs?event=release&per_page=30" --jq \
        '[.workflow_runs[] | select(.head_branch == "'"${TAG}"'")][0] | if . then "\(.id) \(.status) \(.conclusion)" else "" end' || true)
    case "${run}" in
    '') echo none ;;
    *' completed success')
        case $(gh api "${PROJECT}/actions/runs/${run%% *}/jobs?per_page=100" --jq \
            '[.jobs[] | select(.name | startswith("publish")) | .conclusion][0] // ""' || true) in
        success) echo signing ;;
        *) echo nothing ;;
        esac ;;
    *' completed '*) echo failed ;;
    *) echo running ;;
    esac
}

lib=$(newest)
out=
case "${TAG}" in
*[!0-9A-Za-z.-]*) ;;
v[0-9]*) out=$(gh api "${PROJECT}/releases/tags/${TAG}" --jq '.published_at // ""' || true) ;;
esac
# A branch, a commit, or a tag that is no release: the newest there is.
[ -n "${out}" ] || { printf '%s\n' "${lib}"; exit 0; }

round=0 unseen=0 ended=0
while [ -z "${lib}" ] || [ "$(digits "${lib}")" -lt "$(digits "${out}")" ]; do
    why=
    case $(making) in
    nothing) say "${TAG} changed nothing in the drivers: ${lib:-none} holds for it"; break ;;
    failed) why="its run failed" ;;
    none) unseen=$((unseen + 1)); [ "${unseen}" -le "${STARTING}" ] || why="no run of it was seen" ;;
    signing) ended=$((ended + 1)); [ "${ended}" -le "${SIGNING}" ] || why="its signature did not come" ;;
    esac
    round=$((round + 1))
    [ -n "${why}" ] || [ "${round}" -le "${ROUNDS}" ] || why="it was not there in time"
    if [ -n "${why}" ]; then
        echo "::warning::the module library of ${TAG} is not there, ${why}: ${lib:-none} goes in, and the appliance builds its driver from the sources" >&2
        break
    fi
    [ "${round}" -gt 1 ] || say "the library of ${TAG} is being made; waiting for it"
    sleep "${PAUSE}"
    lib=$(newest)
done
printf '%s\n' "${lib}"

# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Pass only when a deliberately broken NixOS test fails at its own assertion, proving the
# corresponding check can detect the regression. Other failures (evaluation, dependencies,
# VM startup) do not print the marker, so they fail this check too.
{pkgs}: {
  test,
  marker,
}: let
  failed = pkgs.testers.testBuildFailure (test // {overrideAttrs = test.overrideTestDerivation;});
in
  pkgs.runCommand "${test.name}-proves-regression" {} ''
    log=${failed}/testBuildFailure.log
    if ! grep -qE 'AssertionError: CHECKS_V2_REGRESSION:${marker}([[:space:]:]|$)' "$log"; then
      cat "$log"
      echo "regression test failed without the CHECKS_V2_REGRESSION:${marker} assertion" >&2
      exit 1
    fi
    touch $out
  ''

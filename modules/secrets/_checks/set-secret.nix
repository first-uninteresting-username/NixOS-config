# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs set-secret against a disposable key. The run0 stub replaces only the privilege change and
# the root-only identity.
{
  pkgs,
  setSecret,
}: let
  run0 = pkgs.writeShellScriptBin "run0" ''
    case $1 in
      */sops-easy) shift; exec sops "$@" ;;
      *) exec "$@" ;;
    esac
  '';
in
  pkgs.runCommand "secrets-set-secret" {
    nativeBuildInputs = [pkgs.age pkgs.sops run0 setSecret];
  } ''
    export HOME=$TMPDIR
    age-keygen -o key.txt
    export SOPS_AGE_KEY_FILE=$PWD/key.txt
    mkdir -p repo/secrets
    cd repo
    printf 'EXISTING: old\nnested:\n    keys:\n        first: keep\n' > secrets/secrets.yaml
    sops --encrypt --in-place --age "$(age-keygen -y "$SOPS_AGE_KEY_FILE")" secrets/secrets.yaml
    get() { sops --decrypt --extract "$1" secrets/secrets.yaml; }

    printf 'a "quoted" \\ $value\n' | set-secret EXISTING
    [ "$(get '["EXISTING"]')" = 'a "quoted" \ $value' ]

    printf 'line one\nline two\n' > ../multiline
    set-secret --file ../multiline nested/keys/second
    get '["nested"]["keys"]["second"]' | cmp - ../multiline
    [ "$(get '["nested"]["keys"]["first"]')" = keep ]

    printf new | set-secret other/host
    [ "$(get '["other"]["host"]')" = new ]

    cp secrets/secrets.yaml ../before
    ! set-secret EXISTING < /dev/null
    ! printf x | set-secret 'bad"name'
    cmp secrets/secrets.yaml ../before
    touch "$out"
  ''

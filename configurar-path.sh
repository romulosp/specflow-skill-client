#!/usr/bin/env sh
set -eu

SPECFLOW_HOME=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
export SPECFLOW_HOME

case ":$PATH:" in
  *":$SPECFLOW_HOME/bin:"*) ;;
  *) PATH="$SPECFLOW_HOME/bin:$PATH" ;;
esac
export PATH

printf 'SPECFLOW_HOME=%s\n' "$SPECFLOW_HOME"
printf 'PATH inclui %s/bin\n' "$SPECFLOW_HOME"
printf 'Sessao pronta. Execute specflow --version para conferir.\n'

if [ -n "${BASH_VERSION:-}" ]; then
  exec bash
elif [ -n "${ZSH_VERSION:-}" ]; then
  exec zsh
else
  exec "${SHELL:-/bin/sh}"
fi

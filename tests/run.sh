#!/usr/bin/env bash
# Run the Workshop test suite (standard library only; never touches the running desktop).
cd "$(dirname "$(readlink -f "$0")")/.." && exec python3 -m unittest discover -s tests "$@"

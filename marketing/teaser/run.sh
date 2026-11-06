#!/bin/zsh
# Asks for your fal key (hidden), uses it for this run only, never writes it anywhere.
cd "$(dirname "$0")"
read -rs "FAL_KEY?Paste your fal API key and press Return: "
echo
if [[ -z "$FAL_KEY" ]]; then echo "No key entered."; exit 1; fi
FAL_KEY="$FAL_KEY" python3 -I seedance.py "$@"

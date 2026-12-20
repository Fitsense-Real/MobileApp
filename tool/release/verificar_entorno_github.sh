#!/usr/bin/env bash
# Comprueba, desde GitHub Actions y sin leer ningún secreto, que un entorno de GitHub está protegido como exige
# la distribución oficial (docs/distribucion/APP_DISTRIBUTION_PRODUCCION.md):
#   - Deployment branches: política personalizada que permite ÚNICAMENTE la rama main;
#   - con «revisores», además, que exige la aprobación manual de un revisor (Required reviewers).
#
# Uso: tool/release/verificar_entorno_github.sh <entorno> [revisores]
# Requiere gh y jq, GH_TOKEN con permiso «actions: read» y GITHUB_REPOSITORY.
set -euo pipefail

entorno="${1:?Uso: $0 <entorno> [revisores]}"
exigir_revisores="${2:-}"
repo="${GITHUB_REPOSITORY:?Falta GITHUB_REPOSITORY}"

datos=$(gh api "repos/$repo/environments/$entorno")
fallos=()

if [[ "$(jq -r '.deployment_branch_policy.custom_branch_policies // false' <<<"$datos")" != "true" ]]; then
  fallos+=("Deployment branches no es una lista personalizada (debe permitir solo main)")
else
  ramas=$(gh api "repos/$repo/environments/$entorno/deployment-branch-policies" --jq '[.branch_policies[] | "\(.type // "branch"):\(.name)"] | sort | join(",")')
  [[ "$ramas" == "branch:main" ]] || fallos+=("Deployment branches debe ser solo main (ahora: ${ramas:-ninguna})")
fi

if [[ "$exigir_revisores" == "revisores" ]]; then
  jq -e '[.protection_rules[]?.type] | index("required_reviewers")' >/dev/null <<<"$datos" || fallos+=("no exige revisores (Required reviewers)")
fi

if (( ${#fallos[@]} )); then
  printf 'El entorno %s no está protegido como exige la distribución oficial:\n' "$entorno"; printf ' - %s\n' "${fallos[@]}"; exit 1
fi
echo "Entorno $entorno: solo main${exigir_revisores:+ y con revisores obligatorios}."

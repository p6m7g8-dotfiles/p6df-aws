#!/bin/sh
# Shared AWS and model settings for tools that run a model on AWS Bedrock,
# such as pi-ergo and opencode-ergo. Source this file, do not run it:
#   . ergo-env.sh
# Sourcing sets and exports the environment below and defines ergo_env_login.
# It never logs in by itself; callers run ergo_env_login on purpose.
# Env in:  ERGO_MODEL (default us.amazon.ergo-1.0), ERGO_REGION (default us-west-2),
#          ERGO_PROFILE (falls back to AWS_PROFILE),
#          ERGO_AWS_CONFIG_FILE (falls back to AWS_CONFIG_FILE).
# Env out: ERGO_MODEL (resolved), AWS_REGION, and AWS_PROFILE and
#          AWS_CONFIG_FILE when their ERGO_ values are set.
# Org specific values belong in your own private module.

if [ -n "${ERGO_AWS_CONFIG_FILE:-}" ]; then
  # a literal ~/ (quoted in the env value) is expanded here on purpose
  # shellcheck disable=SC2088
  case $ERGO_AWS_CONFIG_FILE in
    "~/"*) ERGO_AWS_CONFIG_FILE="$HOME/${ERGO_AWS_CONFIG_FILE#\~/}" ;;
  esac
  export AWS_CONFIG_FILE="$ERGO_AWS_CONFIG_FILE"
fi
if [ -n "${ERGO_PROFILE:-}" ]; then
  export AWS_PROFILE="$ERGO_PROFILE"
fi
export AWS_REGION="${ERGO_REGION:-us-west-2}"
export ERGO_MODEL="${ERGO_MODEL:-us.amazon.ergo-1.0}"
# static keys outrank a profile in the SDK chain; drop them so the profile (SSO) applies
if [ -n "${AWS_PROFILE:-}" ]; then
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_BEARER_TOKEN_BEDROCK
fi

# ergo_env_login [NAME]: log in only for a missing or expired SSO session and
# report any other failure as is, prefixed with NAME. Returns 1 on failure.
ergo_env_login() {
  if ! ergo_env_sts_err=$(aws sts get-caller-identity 2>&1 >/dev/null); then
    case $ergo_env_sts_err in
      *"Token has expired"* | *"SSO session"* | *"SSO Token"* | *"aws sso login"*)
        aws sso login ${AWS_PROFILE:+--profile "$AWS_PROFILE"} || return 1
        ;;
      *)
        printf '%s: aws sts get-caller-identity failed:\n%s\n' "${1:-ergo-env}" "$ergo_env_sts_err" >&2
        return 1
        ;;
    esac
  fi
  return 0
}
